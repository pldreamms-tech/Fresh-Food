import 'package:baoxianji/logic/expiry.dart';
import 'package:baoxianji/logic/shelf_life.dart';
import 'package:baoxianji/models/food_item.dart';
import 'package:baoxianji/screens/detail_screen.dart';
import 'package:baoxianji/screens/food_form_screen.dart';
import 'package:baoxianji/screens/home_screen.dart';
import 'package:baoxianji/theme/bao_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final today = DateTime(2026, 12, 5);

  FoodItem sample({
    required int id,
    required String name,
    required DateTime expiry,
    StorageMethod method = StorageMethod.cold,
    String location = '冰箱冷藏室',
  }) {
    return FoodItem(
      id: id,
      name: name,
      productionDate: DateTime(2026, 11, 20),
      expiryDate: expiry,
      method: method,
      location: location,
      createdAt: DateTime(2026, 11, 20),
    );
  }

  final foods = [
    sample(id: 1, name: '纯牛奶', expiry: DateTime(2027, 1, 2)),
    sample(id: 2, name: '全麦面包', expiry: DateTime(2026, 12, 3), method: StorageMethod.ambient, location: '橱柜'),
    sample(id: 3, name: '土鸡蛋', expiry: DateTime(2027, 1, 19)),
  ];

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: baoTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: child,
    );
  }

  testWidgets('home shows days, status, storage, and filters', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      wrap(
        HomeScreen(
          items: foods,
          today: today,
          onAdd: () {},
          onOpen: (_) {},
          onOpenReminders: () {},
        ),
      ),
    );
    expect(find.text('纯牛奶'), findsOneWidget);
    expect(find.text('全麦面包'), findsOneWidget);
    expect(find.text('土鸡蛋'), findsOneWidget);
    expect(find.text('即将到期'), findsWidgets);
    expect(find.text('已过期'), findsWidgets);
    expect(find.text('正常'), findsOneWidget);
    expect(find.textContaining('冷藏 · 冰箱冷藏室'), findsWidgets);
    expect(find.text('拍照添加'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-expired')));
    await tester.pump();
    expect(find.text('全麦面包'), findsOneWidget);
    expect(find.text('纯牛奶'), findsNothing);
    expect(find.text('土鸡蛋'), findsNothing);

    await tester.tap(find.byKey(const Key('filter-soon')));
    await tester.pump();
    expect(find.text('纯牛奶'), findsOneWidget);
    expect(find.text('全麦面包'), findsNothing);
  });

  testWidgets('empty home asks the family to take a photo', (tester) async {
    await tester.pumpWidget(
      wrap(
        HomeScreen(
          items: const [],
          today: today,
          onAdd: () {},
          onOpen: (_) {},
          onOpenReminders: () {},
        ),
      ),
    );
    expect(find.byKey(const Key('home-empty')), findsOneWidget);
    expect(find.text('家里还没有记下的食物'), findsOneWidget);
    expect(find.text('拍照添加'), findsOneWidget);
  });

  testWidgets('detail eaten button asks before leaving the fridge', (tester) async {
    var eaten = false;
    final milk = sample(id: 1, name: '纯牛奶', expiry: DateTime(2027, 1, 2));
    await tester.pumpWidget(
      wrap(
        DetailScreen(
          item: milk,
          today: today,
          onEdit: () {},
          onDelete: () {},
          onEaten: () async {
            eaten = true;
          },
        ),
      ),
    );
    expect(find.text('无照片'), findsOneWidget);
    expect(find.textContaining('28', findRichText: true), findsWidgets);
    expect(find.text('即将到期'), findsOneWidget);
    await tester.tap(find.byKey(const Key('eaten-button')));
    await tester.pumpAndSettle();
    expect(find.text('确定已经吃完了吗？'), findsOneWidget);
    expect(eaten, isFalse);
    await tester.tap(find.byKey(const Key('confirm-eaten')));
    await tester.pumpAndSettle();
    expect(eaten, isTrue);
  });

  testWidgets('form requires a name and an expiry date', (tester) async {
    await tester.pumpWidget(
      wrap(
        FoodFormScreen(
          initialName: '',
          onSubmit: (_) async {},
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('save-button')));
    await tester.pump();
    expect(find.text('请填写食品名称'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('food-name')), '纯牛奶');
    await tester.tap(find.byKey(const Key('save-button')));
    await tester.pump();
    expect(find.text('请选择保质期至，或填写保质期时长'), findsOneWidget);
  });

  testWidgets('shelf life fills the expiry date from the production date', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      wrap(
        FoodFormScreen(
          initialName: '纯牛奶',
          onSubmit: (_) async {},
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('shelf-months')), '1');
    await tester.pump();
    final expiry = addCalendarDuration(dateOnly(DateTime.now()), const ShelfLife(years: 0, months: 1, days: 0));
    expect(find.text(formatYmd(expiry)), findsOneWidget);

    await tester.enterText(find.byKey(const Key('shelf-months')), '');
    await tester.enterText(find.byKey(const Key('shelf-years')), '1');
    await tester.pump();
    final next = addCalendarDuration(dateOnly(DateTime.now()), const ShelfLife(years: 1, months: 0, days: 0));
    expect(find.text(formatYmd(next)), findsOneWidget);
  });
}
