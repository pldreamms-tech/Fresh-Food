import 'package:material_ui/material_ui.dart';

import 'navigation.dart';
import 'screens/detail_screen.dart';
import 'screens/shell_screen.dart';
import 'state/food_store.dart';
import 'theme/bao_theme.dart';

class BaoApp extends StatefulWidget {
  const BaoApp({required this.store, required this.router, super.key});

  final FoodStore store;
  final FoodRouter router;

  @override
  State<BaoApp> createState() => _BaoAppState();
}

class _BaoAppState extends State<BaoApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.router.flush((id) => DetailRoute(foodId: id));
    });
  }

  @override
  Widget build(BuildContext context) {
    return FoodScope(
      store: widget.store,
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
        title: '保鲜记',
        debugShowCheckedModeBanner: false,
        theme: baoTheme(),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            if (!widget.store.ready) return const _BootScreen();
            final error = widget.store.loadError;
            if (error != null) return _ErrorScreen(message: error);
            return const ShellScreen();
          },
        ),
      ),
    );
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: BaoColors.background,
      body: Center(child: Text('保鲜记', style: logoStyle)),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.4)),
        ),
      ),
    );
  }
}
