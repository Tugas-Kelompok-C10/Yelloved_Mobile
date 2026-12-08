import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

import 'package:yelloved_mobile/account_profile/account_profile_page.dart';
import 'package:yelloved_mobile/home/home_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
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

  void showHome() => _selectTab(0);

  void showCatalogue() => _selectTab(1);

  void _selectTab(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedIndex = index;
    });
  }

  CustomTopNav _topNav() =>
      CustomTopNav(onLogoTap: showHome, onSearchTap: showCatalogue);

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
          const AccountProfilePage(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.gradient),
        child: NavigationBar(
          backgroundColor: Colors.transparent,
          indicatorColor: AppColors.text.withValues(alpha: .18),
          elevation: 0,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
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
            NavigationDestination(
              icon: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.text, width: 1.5),
                ),
                child: const Text(
                  'U',
                  style: TextStyle(
                    color: AppColors.violet,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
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
