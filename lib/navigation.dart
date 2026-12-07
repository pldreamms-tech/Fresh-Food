import 'package:material_ui/material_ui.dart';

import 'state/food_store.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class FoodScope extends InheritedNotifier<FoodStore> {
  const FoodScope({required FoodStore store, required super.child, super.key}) : super(notifier: store);

  static FoodStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<FoodScope>();
    assert(scope != null, 'FoodScope 没有包住这个页面');
    return scope!.notifier!;
  }
}

/// Opens a food detail, and ignores a second tap of the same notification.
class FoodRouter {
  FoodRouter(this.navigatorKey);

  final GlobalKey<NavigatorState> navigatorKey;
  int? pending;
  int? _lastId;
  DateTime? _lastAt;

  void open(int id, Widget Function(int id) page) {
    final now = DateTime.now();
    if (_lastId == id && _lastAt != null && now.difference(_lastAt!) < const Duration(seconds: 2)) {
      return;
    }
    final nav = navigatorKey.currentState;
    if (nav == null) {
      pending = id;
      return;
    }
    _lastId = id;
    _lastAt = now;
    nav.push(MaterialPageRoute<void>(builder: (_) => page(id)));
  }

  void flush(Widget Function(int id) page) {
    final id = pending;
    if (id == null) return;
    pending = null;
    open(id, page);
  }
}
