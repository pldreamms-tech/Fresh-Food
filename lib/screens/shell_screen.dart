import 'package:material_ui/material_ui.dart';

import '../logic/expiry.dart';
import '../logic/reminder_frequency.dart';
import '../navigation.dart';
import '../services/calendar_service.dart';
import '../theme/bao_theme.dart';
import 'about_screen.dart';
import 'all_foods_screen.dart';
import 'camera_screen.dart';
import 'detail_screen.dart';
import 'home_screen.dart';
import 'mine_screen.dart';
import 'places_screen.dart';
import 'share_screen.dart';
import 'reminders_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  int _index = 0;
  bool? _notificationsOn;
  bool? _exactAlarmOn;
  bool? _calendarOn;
  String? _calendarHint;
  SoonFrequency _frequency = SoonFrequency.once;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPermission());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermission();
      FoodScope.of(context).syncQuietly();
    }
  }

  Future<void> _refreshPermission() async {
    if (!mounted) return;
    final store = FoodScope.of(context);
    final access = await store.notifications.refreshAccess();
    final calendarEnabled = await store.calendar.isEnabled();
    final calendarGranted = await store.calendar.hasPermission();
    final frequency = await store.calendar.frequency();
    String? hint;
    if (calendarEnabled && calendarGranted) {
      hint = await store.calendar.reconcile(store.items, allowSoon: false);
    }
    if (!mounted) return;
    setState(() {
      _notificationsOn = access.notificationsEnabled;
      _exactAlarmOn = access.exactAlarm;
      _calendarOn = calendarEnabled && calendarGranted;
      _calendarHint = hint;
      _frequency = frequency;
    });
    await store.syncQuietly();
  }

  Future<CalendarToggleResult> _setCalendar(bool value) async {
    final store = FoodScope.of(context);
    if (!value) {
      await store.calendar.setEnabled(false);
      await store.calendar.deleteAllOwned();
      if (!mounted) return const CalendarToggleResult(on: false);
      setState(() {
        _calendarOn = false;
        _calendarHint = null;
      });
      return const CalendarToggleResult(on: false);
    }
    final granted = await store.calendar.requestPermission();
    if (!granted) {
      if (!mounted) return const CalendarToggleResult(on: false);
      setState(() => _calendarOn = false);
      return const CalendarToggleResult(
        on: false,
        message: '没有日历权限，保鲜记就不能把到期提醒写进系统日历。只靠应用通知的话，手机在后台时可能响不了。请到系统设置里允许本应用读取和写入日历。这项权限只用来添加、更新和删除保鲜记自己的到期提醒，不会查看或改动你的其他日程。',
      );
    }
    await store.calendar.setEnabled(true);
    final hint = await store.calendar.reconcile(store.items, allowSoon: true);
    if (!mounted) return CalendarToggleResult(on: true, message: hint);
    setState(() {
      _calendarOn = true;
      _calendarHint = hint;
    });
    return CalendarToggleResult(on: true, message: hint);
  }

  Future<void> _setFrequency(SoonFrequency value) async {
    final store = FoodScope.of(context);
    final hint = await store.applyFrequency(value);
    if (!mounted) return;
    setState(() {
      _frequency = value;
      if (hint != null) _calendarHint = hint;
    });
  }

  Future<ReminderTestResult> _testReminder() async {
    final store = FoodScope.of(context);
    final enabled = await store.calendar.isEnabled();
    final wasOn = _calendarOn == true;
    final sent = await store.notifications.showTestNotification();
    if (!enabled) {
      return ReminderTestResult(
        notificationSent: sent,
        calendarWritten: false,
        calendarDenied: false,
        noCalendar: false,
        calendarEnabled: false,
      );
    }
    final write = await store.calendar.writeTest();
    if (write.ok) {
      final hint = await store.calendar.reconcile(store.items, allowSoon: !wasOn);
      if (mounted) {
        setState(() {
          _calendarOn = true;
          _calendarHint = hint;
        });
      }
    }
    return ReminderTestResult(
      notificationSent: sent,
      calendarWritten: write.ok,
      calendarDenied: write.denied,
      noCalendar: write.noCalendar,
      calendarEnabled: true,
    );
  }

  Future<void> _enableNotifications() async {
    final store = FoodScope.of(context);
    final enabled = await store.notifications.ensurePermission();
    final access = await store.notifications.refreshAccess();
    if (!mounted) return;
    setState(() {
      _notificationsOn = access.notificationsEnabled ?? enabled;
      _exactAlarmOn = access.exactAlarm;
    });
    if (access.notificationsEnabled == false) {
      await store.notifications.openNotificationSettings();
    }
  }

  void _openDetail(int id) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DetailRoute(foodId: id)));
  }

  void _openCamera() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CameraScreen()));
  }

  void _openShare() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShareScreen()));
  }

  void _openReminderSettings() {
    final store = FoodScope.of(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: BaoColors.background,
          body: SafeArea(
            child: RemindersScreen(
              notificationsOn: _notificationsOn,
              exactAlarmOn: _exactAlarmOn,
              onEnable: _enableNotifications,
              onTestNotification: _testReminder,
              onClearCalendarTest: () => store.calendar.deleteTest(),
              calendarOn: _calendarOn,
              calendarHint: _calendarHint,
              onCalendarChanged: _setCalendar,
              onOpenCalendarSettings: () => store.calendar.openPermissionSettings(),
              frequency: _frequency,
              onFrequency: _setFrequency,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = FoodScope.of(context);
    final today = dateOnly(DateTime.now());
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: [
            HomeScreen(
              items: store.active,
              today: today,
              onAdd: _openCamera,
              onOpen: (item) => _openDetail(item.id!),
              onOpenReminders: _openReminderSettings,
            ),
            AllFoodsScreen(
              items: store.items,
              places: store.places,
              today: today,
              onOpen: (item) => _openDetail(item.id!),
            ),
            MineScreen(
              onOpenReminders: _openReminderSettings,
              onOpenPlaces: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PlacesScreen())),
              onOpenShare: _openShare,
              onOpenAbout: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen())),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _NavBar(
        index: _index,
        onChanged: (index) => setState(() => _index = index),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BaoColors.white,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: BaoColors.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                _item(0, Icons.home_rounded, '首页'),
                _item(1, Icons.kitchen_rounded, '所有食品'),
                _item(2, Icons.person_rounded, '我的'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int value, IconData icon, String label) {
    final selected = index == value;
    final color = selected ? BaoColors.primary : BaoColors.inkSoft;
    return Expanded(
      child: InkWell(
        onTap: () => onChanged(value),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: color, fontSize: 14, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
