import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';

import 'package:yelloved_mobile/chat/chat_page.dart';
import 'package:yelloved_mobile/search/global_search_page.dart';
import 'package:yelloved_mobile/transactions/transaction_page.dart';

class HomeTabScope extends InheritedWidget {
  const HomeTabScope({
    super.key,
    required this.selectHome,
    required super.child,
  });

  final VoidCallback selectHome;

  static HomeTabScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeTabScope>();

  @override
  bool updateShouldNotify(HomeTabScope oldWidget) =>
      oldWidget.selectHome != selectHome;
}

class CustomTopNav extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback? onSearchTap;
  final VoidCallback? onLogoTap;

  const CustomTopNav({super.key, this.onSearchTap, this.onLogoTap});

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.violet,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              button: true,
              label: 'Go to Home',
              child: InkWell(
                onTap:
                    onLogoTap ??
                    () {
                      final home = HomeTabScope.maybeOf(context);
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      home?.selectHome();
                    },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Image.asset(
                    'assets/images/yelloved_logo.png',
                    width: 48,
                    height: 40,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Row(
              children: [
                IconButton(
                  icon: const Icon(CupertinoIcons.search),
                  color: AppColors.text,
                  tooltip: 'Search items and wanted posts',
                  onPressed:
                      onSearchTap ??
                      () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const GlobalSearchPage(),
                          ),
                        );
                      },
                ),
                IconButton(
                  tooltip: 'Cart',
                  icon: const Icon(CupertinoIcons.cart),
                  color: AppColors.text,
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).pushNamed<void>(CartPage.routeName);
                  },
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.time),
                  color: AppColors.text,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const TransactionPage(),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Chats',
                  icon: const Icon(Icons.forum_outlined),
                  color: AppColors.text,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const ChatPage()),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
