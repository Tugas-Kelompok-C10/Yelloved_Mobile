import 'package:flutter/material.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/addresses_page.dart';
import 'package:yelloved_mobile/account_profile/change_password_page.dart';
import 'package:yelloved_mobile/account_profile/edit_profile_page.dart';
import 'package:yelloved_mobile/account_profile/payment_methods_page.dart';
import 'package:yelloved_mobile/chat/chat_page.dart';
import 'package:yelloved_mobile/item_matching/item_matching.dart';
import 'package:yelloved_mobile/theme/app_assets.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/transactions/transaction_page.dart';

/// Mobile version of the website's account settings: the tabbed panel
/// (Personal details, Addresses, Payment methods, Privacy & Security) with
/// the sidebar links moved into a drawer.
class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key, required this.api});

  final AccountApi api;

  static const _tabs = [
    'Personal details',
    'Addresses',
    'Payment methods',
    'Privacy & Security',
  ];

  Future<void> _logout(BuildContext context) async {
    final navigator = Navigator.of(context);
    await api.logout();
    navigator.popUntil((route) => route.isFirst);
  }

  void _open(BuildContext context, Widget page) {
    Navigator.pop(context); // close the drawer
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = api.session.profile?['username']?.toString() ?? 'Account';
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.person_outline),
              const SizedBox(width: 8),
              Flexible(child: Text(username, overflow: TextOverflow.ellipsis)),
            ],
          ),
          actions: [
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Account menu',
                onPressed: () => Scaffold.of(context).openEndDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.text,
            unselectedLabelColor: AppColors.textHover,
            indicatorColor: AppColors.text,
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: [for (final tab in _tabs) Tab(text: tab)],
          ),
        ),
        endDrawer: Drawer(
          backgroundColor: AppColors.lightPaper,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 26,
                        backgroundImage: AssetImage(AppAssets.defaultProfile),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          username,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: AppColors.border),
                const _MenuHeading('Inbox'),
                _MenuLink(
                  label: 'Chat',
                  onTap: () => _open(context, const ChatPage()),
                ),
                const _MenuHeading('Matching'),
                _MenuLink(
                  label: 'Requests & Offers',
                  onTap: () => _open(context, const MatchingPage()),
                ),
                const _MenuHeading('Purchase'),
                _MenuLink(
                  label: 'Transaction history',
                  onTap: () => _open(context, const TransactionPage()),
                ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () => _logout(context),
                      icon: const Icon(Icons.logout),
                      label: const Text('Log out'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            EditProfilePage(api: api, embedded: true),
            AddressesPage(api: api, embedded: true),
            PaymentMethodsPage(api: api, embedded: true),
            ChangePasswordPage(api: api, embedded: true),
          ],
        ),
      ),
    );
  }
}

class _MenuHeading extends StatelessWidget {
  const _MenuHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
    child: Text(
      label,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}

class _MenuLink extends StatelessWidget {
  const _MenuLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 24),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppColors.border, width: 3)),
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 20, right: 24),
        title: Text(label, style: const TextStyle(fontSize: 16)),
        onTap: onTap,
      ),
    ),
  );
}
