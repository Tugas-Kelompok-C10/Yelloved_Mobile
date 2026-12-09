import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/cart/cart_api.dart';
import 'package:yelloved_mobile/core/app_session.dart';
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

final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

class CustomTopNav extends StatefulWidget implements PreferredSizeWidget {
  final VoidCallback? onSearchTap;
  final VoidCallback? onLogoTap;

  const CustomTopNav({super.key, this.onSearchTap, this.onLogoTap});

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  State<CustomTopNav> createState() => _CustomTopNavState();
}

class _CustomTopNavState extends State<CustomTopNav> with RouteAware {
  final _cartApi = CartApi();
  String? _authorization;
  int _cartCount = 0;
  PageRoute<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _route) {
      if (_route != null) appRouteObserver.unsubscribe(this);
      _route = route;
      appRouteObserver.subscribe(this, route);
    }
    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization != _authorization) {
      _authorization = authorization;
      _cartCount = 0;
      if (authorization != null) _refreshCartCount(authorization);
    }
  }

  @override
  void didPopNext() {
    final authorization = _authorization;
    if (authorization != null) _refreshCartCount(authorization);
  }

  Future<void> _refreshCartCount(String authorization) async {
    try {
      final entries = await _cartApi.fetchCart(authorization);
      if (!mounted || authorization != _authorization) return;
      setState(() => _cartCount = entries.length);
    } catch (_) {
      // Keep the last known count when the cart cannot be refreshed.
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _cartApi.close();
    super.dispose();
  }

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
                    widget.onLogoTap ??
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
                      widget.onSearchTap ??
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
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(CupertinoIcons.cart),
                      if (_cartCount > 0)
                        Positioned(
                          right: -9,
                          top: -8,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: const BoxDecoration(
                              color: AppColors.lightYellow,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _cartCount > 99 ? '99+' : '$_cartCount',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                    ],
                  ),
                  color: AppColors.text,
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).pushNamed<void>(CartPage.routeName).then((_) {
                      final authorization = _authorization;
                      if (authorization != null) _refreshCartCount(authorization);
                    });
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
