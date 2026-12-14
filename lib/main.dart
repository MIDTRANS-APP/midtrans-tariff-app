import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'data/funnel.dart';
import 'data/funnel_firebase.dart';
import 'firebase_options.dart';
import 'ui/about_screen.dart';
import 'ui/favorites_screen.dart';
import 'ui/mira_screen.dart';
import 'ui/search_screen.dart';
import 'ui/sign_in_gate.dart';
import 'ui/theme.dart';

final _messenger = GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  state.push.onForeground = (title, body) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(title.isEmpty ? body : '$title\n$body'), duration: const Duration(seconds: 6)),
      );
  // funnel events to Firebase Analytics once Firebase is up (no personal data)
  Funnel.sink = const FirebaseFunnel();
  ensureFirebase().then((ok) {
    if (ok) FirebaseFunnel.setup();
  });
  // a request or message written offline has gone (owner 2026-11-30)
  state.outbox.onSent = (item, number) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(state.s.queuedSent(item.kind == 'ship' ? (number ?? '') : null)), duration: const Duration(seconds: 6)),
      );
  state.start();
  runApp(TariffApp(state: state));
}

class TariffApp extends StatelessWidget {
  const TariffApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: Builder(builder: (context) {
        final app = AppScope.of(context);
        return MaterialApp(
          title: app.s.appName,
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: _messenger,
          theme: buildTheme(),
          builder: (context, child) => BottomSafe(child: child!),
          locale: Locale(app.lang),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const SignInGate(child: HomeShell()),
        );
      }),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  AppState? _app;

  void _home() {
    if (mounted && _tab != 0) setState(() => _tab = 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (!identical(app, _app)) {
      _app?.homeSignal.removeListener(_home);
      _app = app..homeSignal.addListener(_home);
    }
  }

  @override
  void dispose() {
    _app?.homeSignal.removeListener(_home);
    super.dispose();
  }

  int _tab = 0;
  bool _miraOpened = false; // MIRA loads only once its tab is first opened

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).s;
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        const SearchScreen(),
        const FavoritesScreen(),
        _miraOpened ? const MiraScreen() : const SizedBox.shrink(),
        const AboutScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          if (i == 2) _miraOpened = true;
        }),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.search), label: s.tabSearch),
          NavigationDestination(icon: const Icon(Icons.star_border), selectedIcon: const Icon(Icons.star), label: s.tabFavorites),
          NavigationDestination(icon: const Icon(Icons.chat_bubble_outline), label: s.tabMira),
          NavigationDestination(icon: const Icon(Icons.info_outline), label: s.tabAbout),
        ],
      ),
    );
  }
}
