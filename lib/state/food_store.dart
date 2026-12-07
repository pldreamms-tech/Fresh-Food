import 'package:flutter/foundation.dart';

import '../data/food_repository.dart';
import '../logic/expiry.dart';
import '../logic/reminder_frequency.dart';
import '../models/food_item.dart';
import '../services/calendar_service.dart';
import '../services/household_sync.dart';
import '../services/notification_service.dart';
import '../services/nutstore_exception.dart';
import '../services/photo_store.dart';

class SaveOutcome {
  const SaveOutcome({
    required this.item,
    required this.plan,
    required this.notificationsEnabled,
    this.syncError,
  });

  final FoodItem item;
  final ReminderPlan plan;
  final bool notificationsEnabled;
  final String? syncError;

  String get message {
    final base = saveConfirmation(item.name, plan, notificationsEnabled: notificationsEnabled);
    if (syncError == null || syncError!.isEmpty) return base;
    return '$base $syncError';
  }
}

class FoodStore extends ChangeNotifier {
  FoodStore(this.repository, this.notifications, this.sharing, {CalendarService? calendar}) : calendar = calendar ?? CalendarService();

  final FoodRepository repository;
  final NotificationService notifications;
  final HouseholdSync sharing;
  final CalendarService calendar;

  List<FoodItem> items = const [];
  List<String> places = const [];
  SoonFrequency frequency = SoonFrequency.once;
  bool ready = false;
  String? loadError;
  String? lastSyncError;

  List<FoodItem> get active => items.where((item) => item.isActive).toList();

  List<FoodItem> get finished {
    final done = items.where((item) => item.deletedAt == null && item.finishedAt != null).toList();
    done.sort((a, b) => (b.finishedAt ?? b.createdAt).compareTo(a.finishedAt ?? a.createdAt));
    return done;
  }

  FoodItem? byId(int id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> load() async {
    try {
      items = await repository.all();
      loadError = null;
    } catch (_) {
      ready = true;
      loadError = '手账暂时打不开，请完全退出应用后再开一次。';
      notifyListeners();
      return;
    }
    places = await repository.activePlaceNames();
    ready = true;
    notifyListeners();
    try {
      frequency = await calendar.frequency();
      await notifications.reconcile(items, frequency: frequency);
    } catch (_) {}
    try {
      await calendar.reconcile(items, allowSoon: false);
    } catch (_) {}
    try {
      await PhotoStore.sweepUnreferenced(items.map((item) => item.imagePath));
    } catch (_) {}
  }

  Future<String?> syncQuietly() async {
    try {
      final run = await sharing.syncIfEnabled();
      return await _applySyncRun(run);
    } on NutstoreException catch (error) {
      lastSyncError = error.message;
      return error.message;
    }
  }

  Future<SaveOutcome> create(FoodDraft draft) async {
    final enabled = await notifications.ensurePermission();
    final now = DateTime.now().toUtc();
    final saved = await repository.insert(
      FoodItem(
        name: draft.name,
        productionDate: draft.productionDate,
        expiryDate: draft.expiryDate,
        method: draft.method,
        location: draft.location,
        imagePath: draft.imagePath,
        imageSha: await PhotoStore.sha256Of(draft.imagePath),
        shelfYears: draft.shelfYears,
        shelfMonths: draft.shelfMonths,
        shelfDays: draft.shelfDays,
        remindOn: draft.remindOn,
        createdAt: now,
        updatedAt: now,
        revision: 1,
      ),
    );
    await repository.addPlace(draft.location);
    places = await repository.activePlaceNames();
    items = [...items, saved];
    notifyListeners();
    final plan = planReminder(expiry: saved.expiryDate, now: DateTime.now(), allowImmediate: true, remindOn: saved.remindOn);
    if (enabled) {
      await notifications.sync(saved, allowImmediate: true, frequency: frequency);
    }
    await _calendarFood(saved, allowSoon: true);
    final syncError = await syncQuietly();
    return SaveOutcome(item: saved, plan: plan, notificationsEnabled: enabled, syncError: syncError);
  }

  Future<SaveOutcome> updateDraft(FoodItem previous, FoodDraft draft) async {
    final enabled = await notifications.ensurePermission();
    final expiryChanged = dateOnly(previous.expiryDate) != dateOnly(draft.expiryDate);
    if (previous.imagePath != null && previous.imagePath != draft.imagePath) {
      await PhotoStore.deleteIfOwned(previous.imagePath);
    }
    final samePhoto = previous.imagePath == draft.imagePath;
    final next = previous.copyWith(
      name: draft.name,
      productionDate: draft.productionDate,
      expiryDate: draft.expiryDate,
      method: draft.method,
      location: draft.location,
      imagePath: draft.imagePath,
      clearImage: draft.imagePath == null,
      imageSha: samePhoto ? previous.imageSha : await PhotoStore.sha256Of(draft.imagePath),
      shelfYears: draft.shelfYears,
      shelfMonths: draft.shelfMonths,
      shelfDays: draft.shelfDays,
      clearShelf: draft.shelfYears == null,
      remindOn: draft.remindOn,
      clearRemind: draft.remindOn == null,
      revision: previous.revision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    await repository.addPlace(draft.location);
    places = await repository.activePlaceNames();
    await repository.update(next);
    _replace(next);
    final now = DateTime.now();
    final remindChanged = formatYmd(effectiveRemindDay(previous)) != formatYmd(effectiveRemindDay(next));
    final plan = planReminder(expiry: next.expiryDate, now: now, allowImmediate: expiryChanged || remindChanged, remindOn: next.remindOn);
    if (enabled) {
      await notifications.sync(next, allowImmediate: expiryChanged || remindChanged, frequency: frequency);
    }
    await _calendarFood(next, allowSoon: expiryChanged || remindChanged || !next.isActive);
    final syncError = await syncQuietly();
    return SaveOutcome(item: next, plan: plan, notificationsEnabled: enabled, syncError: syncError);
  }

  Future<String?> markEaten(int id) async {
    final current = byId(id);
    if (current == null || !current.isActive) return null;
    final next = current.copyWith(
      finishedAt: DateTime.now().toUtc(),
      revision: current.revision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    await repository.update(next);
    await notifications.cancel(id);
    await _calendarFood(next, allowSoon: false);
    _replace(next);
    return syncQuietly();
  }

  Future<String?> restore(int id) async {
    final current = byId(id);
    if (current == null || current.isActive) return null;
    final next = current.copyWith(
      clearFinished: true,
      revision: current.revision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    await repository.update(next);
    _replace(next);
    final within = daysRemaining(next.expiryDate, DateTime.now()) <= soonWithinDays;
    await notifications.sync(next, allowImmediate: within, frequency: frequency);
    await _calendarFood(next, allowSoon: within);
    return syncQuietly();
  }

  Future<String?> delete(int id) async {
    final current = byId(id);
    if (current == null) return null;
    await notifications.cancel(id);
    await calendar.deleteFood(current.syncId);
    if (current.imagePath != null) {
      await PhotoStore.deleteIfOwned(current.imagePath);
    }
    final next = current.copyWith(
      clearImage: true,
      deletedAt: DateTime.now().toUtc(),
      revision: current.revision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    await repository.update(next);
    items = items.where((item) => item.id != id).toList();
    notifyListeners();
    return syncQuietly();
  }

  Future<String?> _applySyncRun(SyncRun? run) async {
    if (run == null) return null;
    for (final id in run.applied.cancelIds) {
      await notifications.cancel(id);
    }
    items = await repository.all();
    places = await repository.activePlaceNames();
    notifyListeners();
    for (final item in items) {
      final id = item.id;
      if (id == null) continue;
      if (!item.isActive) {
        await notifications.cancel(id);
        continue;
      }
      await notifications.sync(item, allowImmediate: run.applied.remindNowIds.contains(id), frequency: frequency);
    }
    try {
      await calendar.reconcile(items, allowSoon: false, soonIds: run.applied.remindNowIds);
    } catch (_) {}
    lastSyncError = run.warning;
    return run.warning;
  }

  Future<void> addPlace(String name) async {
    await repository.addPlace(name);
    places = await repository.activePlaceNames();
    notifyListeners();
    await syncQuietly();
  }

  Future<void> renamePlace(String from, String to) async {
    await repository.renamePlace(from, to);
    items = await repository.all();
    places = await repository.activePlaceNames();
    notifyListeners();
    await syncQuietly();
    try {
      await calendar.reconcile(items, allowSoon: false);
    } catch (_) {}
  }

  Future<void> deletePlace(String name) async {
    await repository.deletePlace(name);
    places = await repository.activePlaceNames();
    notifyListeners();
    await syncQuietly();
  }

  Future<String?> applyFrequency(SoonFrequency value) async {
    frequency = value;
    await calendar.setFrequency(value);
    notifyListeners();
    try {
      await notifications.reconcile(items, frequency: value, replaceSkipped: true);
    } catch (_) {}
    try {
      return await calendar.reconcile(items, allowSoon: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _calendarFood(FoodItem item, {required bool allowSoon}) async {
    try {
      await calendar.upsertFood(item, allowSoon: allowSoon);
    } catch (_) {}
  }

  void _replace(FoodItem next) {
    if (next.deletedAt != null) {
      items = items.where((item) => item.id != next.id).toList();
    } else {
      items = [for (final item in items) if (item.id == next.id) next else item];
    }
    notifyListeners();
  }
}
