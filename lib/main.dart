import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'account_profile/account_profile_page.dart';
import 'core/app_session.dart';
import 'menu.dart';
import 'wanted_board/wanted_api.dart';

void main() {
  runApp(AppSessionScope(session: AppSession(), child: const MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.wantedApi});

  final WantedApi? wantedApi;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Yelloved',
      theme: AppTheme.light,
      routes: {'/account': (_) => const AccountProfilePage()},
      home: MyHomePage(title: 'Yelloved', wantedApi: wantedApi),
    );
  }
}
