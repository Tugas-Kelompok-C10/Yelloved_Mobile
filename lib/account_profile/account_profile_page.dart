import 'package:flutter/material.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/addresses_page.dart';
import 'package:yelloved_mobile/account_profile/change_password_page.dart';
import 'package:yelloved_mobile/account_profile/edit_profile_page.dart';
import 'package:yelloved_mobile/account_profile/payment_methods_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/transactions/transaction_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({super.key});

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends State<AccountProfilePage> {
  late AccountApi _api;
  late AppSession _session;
  bool _initialized = false;
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _registering = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  String? _profileName;
  String? _profileUsername;

  bool get _signedIn => _session.isAuthenticated;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _session = AppSessionScope.of(context);
      _api = AccountApi(session: _session);
      _initialized = true;
    }
    final profile = _session.profile;
    if (_signedIn && profile != null) {
      _profileName = _readName(profile);
      _profileUsername = _readUsername(profile);
    } else if (!_signedIn) {
      _profileName = null;
      _profileUsername = null;
    }
  }

  @override
  void dispose() {
    _api.close();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_registering) {
        await _api.register(
          username: _usernameController.text,
          password: _passwordController.text,
          confirmPassword: _confirmPasswordController.text,
        );
      }
      var profile = await _api.login(
        username: _usernameController.text,
        password: _passwordController.text,
      );
      try {
        profile = await _api.getProfile();
      } on AccountApiException catch (error) {
        // Older Django deployments expose token login without the mobile
        // profile route. The login response already contains the user identity.
        if (error.statusCode != 404) rethrow;
      }
      if (!mounted) return;
      setState(() {
        _profileName = _readName(profile);
        _profileUsername = _readUsername(profile);
      });
    } on AccountApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = _registering && error.statusCode == 404
              ? 'Pendaftaran lewat aplikasi belum tersedia di backend ini. Daftar melalui website Yelloved.'
              : error.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat terhubung ke server: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _readName(Map<String, dynamic> profile) {
    final name = profile['name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    final first = profile['first_name']?.toString().trim() ?? '';
    final last = profile['last_name']?.toString().trim() ?? '';
    final combined = '$first $last'.trim();
    return combined.isEmpty ? _readUsername(profile) : combined;
  }

  String _readUsername(Map<String, dynamic> profile) =>
      profile['username']?.toString() ?? _usernameController.text;

  Future<void> _openPage(Widget page) async {
    setState(() => _error = null);
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    final profile = _session.profile;
    if (mounted && profile != null) {
      setState(() {
        _profileName = _readName(profile);
        _profileUsername = _readUsername(profile);
      });
    }
  }

  Future<void> _logout() async {
    await _api.logout();
    if (!mounted) return;
    setState(() {
      _profileName = null;
      _profileUsername = null;
      _passwordController.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Account & Profile'),
      actions: [
        if (_signedIn)
          IconButton(
            tooltip: 'Sign out',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
      ],
    ),
    body: _signedIn ? _buildProfile() : _buildAuthForm(),
  );

  Widget _buildAuthForm() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.eco_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                _registering ? 'Join Yelloved' : 'Welcome back',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _registering
                    ? 'Create an account to get started.'
                    : 'Sign in to manage your account.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter your username'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  if (_registering && (value ?? '').length < 8) {
                    return 'Use at least 8 characters';
                  }
                  if (value == null || value.isEmpty) {
                    return 'Enter your password';
                  }
                  return null;
                },
              ),
              if (_registering) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscurePassword,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value != _passwordController.text
                      ? 'Passwords do not match'
                      : null,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_registering ? 'Create account' : 'Sign in'),
              ),
              TextButton(
                onPressed: _loading
                    ? null
                    : () => setState(() {
                        _registering = !_registering;
                        _error = null;
                      }),
                child: Text(
                  _registering
                      ? 'Already have an account? Sign in'
                      : 'New to Yelloved? Create an account',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildProfile() {
    final name = _profileName ?? 'Account';
    final initials = name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final photo = _session.profile?['photo']?.toString();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (_error != null) ...[
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 38,
                  foregroundImage: photo == null || photo.isEmpty
                      ? null
                      : NetworkImage(photo),
                  child: Text(initials, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(height: 12),
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text('@${_profileUsername ?? ''}'),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _openPage(EditProfilePage(api: _api)),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit profile'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Account settings',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        _SettingsTile(
          icon: Icons.location_on_outlined,
          title: 'My addresses',
          subtitle: 'Delivery and meet-up addresses',
          onTap: () => _openPage(AddressesPage(api: _api)),
        ),
        _SettingsTile(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Payment methods',
          subtitle: 'Bank accounts and e-wallets',
          onTap: () => _openPage(PaymentMethodsPage(api: _api)),
        ),
        _SettingsTile(
          icon: Icons.lock_outline,
          title: 'Change password',
          subtitle: 'Keep your account secure',
          onTap: () => _openPage(ChangePasswordPage(api: _api)),
        ),
        const SizedBox(height: 20),
        Text(
          'Your activity',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const _ActivityTile(
          icon: Icons.inventory_2_outlined,
          title: 'My items',
          subtitle: 'Items you have posted',
          page: ItemsPage(),
        ),
        const _ActivityTile(
          icon: Icons.push_pin_outlined,
          title: 'My wanted posts',
          subtitle: 'Things you are looking for',
          page: WantedBoardPage(),
        ),
        const _ActivityTile(
          icon: Icons.receipt_long_outlined,
          title: 'Transactions',
          subtitle: 'Your completed and ongoing transactions',
          page: TransactionPage(),
        ),
      ],
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.page,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push<void>(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      ),
    ),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
