import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

import 'package:yelloved_mobile/account_profile/account_profile_page.dart';
import 'package:yelloved_mobile/home/home_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/transactions/transaction_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title, this.wantedApi});

  final String title;
  final WantedApi? wantedApi;

  @override
  MyHomePageState createState() => MyHomePageState();
}

class MyHomePageState extends State<MyHomePage> {
  int _selectedIndex = 0;
  int _transactionRefresh = 0;

  void showHome() => _selectTab(0);

  void showCatalogue() => _selectTab(1);

  void showTransactions() => _selectTab(3);

  void _selectTab(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedIndex = index;
      if (index == 3) _transactionRefresh++;
    });
  }

  CustomTopNav _topNav() => CustomTopNav(onLogoTap: showHome);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: null,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildHome(),
          ItemsPage(topNav: _topNav()),
          WantedBoardPage(
            api: widget.wantedApi,
            onHomeTap: () => _selectTab(0),
          ),
          TransactionPage(key: ValueKey(_transactionRefresh)),
          const AccountProfilePage(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.gradient),
        child: NavigationBar(
          backgroundColor: Colors.transparent,
          indicatorColor: AppColors.text.withValues(alpha: .18),
          elevation: 0,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(CupertinoIcons.house, size: 24),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(CupertinoIcons.square_list, size: 24),
              label: 'Catalogue',
            ),
            NavigationDestination(
              icon: Transform.rotate(
                angle: 0.65,
                child: const Icon(CupertinoIcons.pin, size: 24),
              ),
              label: 'Wanted Board',
            ),
            const NavigationDestination(
              icon: Icon(Icons.list_alt_rounded, size: 24),
              label: 'Transactions',
            ),
            const NavigationDestination(
              icon: Icon(CupertinoIcons.person, size: 24),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHome() {
    return Column(
      children: [
        _topNav(),
        Expanded(
          child: HomePage(
            wantedApi: widget.wantedApi,
            onCatalogue: () => _selectTab(1),
            onWantedBoard: () => _selectTab(2),
          ),
        ),
      ],
    );
  }
}
