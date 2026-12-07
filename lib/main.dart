import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/food_repository.dart';
import 'navigation.dart';
import 'screens/detail_screen.dart';
import 'services/household_sync.dart';
import 'services/notification_service.dart';
import 'state/food_store.dart';
import 'theme/bao_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: BaoColors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final router = FoodRouter(rootNavigatorKey);
  final notifications = NotificationService(
    onOpen: (id) => router.open(id, (foodId) => DetailRoute(foodId: foodId)),
  );
  await notifications.init();
  final repository = FoodRepository();
  final store = FoodStore(repository, notifications, HouseholdSync(repository: repository));
  await store.load();
  final launchedFrom = notifications.takeLaunchId();
  if (launchedFrom != null) router.pending = launchedFrom;
  runApp(BaoApp(store: store, router: router));
}
