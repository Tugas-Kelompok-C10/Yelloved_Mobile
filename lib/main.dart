import 'package:flutter/material.dart';

import 'account_profile/account_profile_page.dart';
import 'cart/cart_page.dart';
import 'core/app_session.dart';
import 'menu.dart';
import 'theme/app_theme.dart';
import 'wanted_board/wanted_api.dart';
import 'widgets/top_nav.dart';

void main() {
  runApp(AppSessionScope(session: AppSession(), child: const MyApp()));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.wantedApi});

  final WantedApi? wantedApi;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _homeKey = GlobalKey<MyHomePageState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorObservers: [appRouteObserver],
      debugShowCheckedModeBanner: false,
      title: 'Yelloved',
      theme: AppTheme.light,
      builder: (_, child) => HomeTabScope(
        selectHome: () => _homeKey.currentState?.showHome(),
        selectTransactions: () =>
            _homeKey.currentState?.showTransactions(),
        child: child!,
      ),
      routes: {
        '/account': (_) => const AccountProfilePage(),
        CartPage.routeName: (context) => CartPage(
          onContinueShopping: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            _homeKey.currentState?.showCatalogue();
          },
        ),
      },
      home: MyHomePage(
        key: _homeKey,
        title: 'Yelloved',
        wantedApi: widget.wantedApi,
      ),
    );
  }
}
