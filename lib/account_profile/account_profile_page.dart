import 'package:flutter/material.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/account_models.dart';
import 'package:yelloved_mobile/account_profile/account_settings_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/item_matching.dart'
    show formatRupiah;
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_create_page.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post_detail_page.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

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
  _ProfileTab _tab = _ProfileTab.posted;
  Future<ReviewSummary>? _reviews;
  int _profileRefreshKey = 0;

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
      _reviews = null;
      _tab = _ProfileTab.posted;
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
              ? 'In-app registration is not available on this backend. Please register on the Yelloved website.'
              : error.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Unable to connect to the server: $error');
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

  Future<void> _refreshProfile() async {
    final reviews = _api.getReviews();
    setState(() {
      _reviews = reviews;
      _profileRefreshKey++;
    });
    try {
      await reviews;
    } catch (_) {
      // The refreshed profile tab keeps its own retry state.
    }
  }

  @override
  Widget build(BuildContext context) => _signedIn
      ? Scaffold(
          body: Column(
            children: [
              const CustomTopNav(),
              Expanded(child: _buildProfile()),
            ],
          ),
        )
      : Scaffold(
          appBar: AppBar(title: const Text('Account & Profile')),
          body: _buildAuthForm(),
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
    final username = _profileUsername ?? '';
    final name = _profileName;
    final photo = _session.profile?['photo']?.toString();
    final reviews = _reviews ??= _api.getReviews();
    return RefreshIndicator(
      onRefresh: _refreshProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          _ProfileCard(
            username: username,
            fullName: name != null && name != username ? name : null,
            photoUrl: photo == null || photo.isEmpty ? null : photo,
            reviews: reviews,
            onEditProfile: () => _openPage(AccountSettingsPage(api: _api)),
            onAddItem: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ItemCreatePage(api: CatalogueApi()),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _ProfileTabs(
            selected: _tab,
            onSelected: (tab) => setState(() => _tab = tab),
          ),
          const SizedBox(height: 16),
          switch (_tab) {
            _ProfileTab.wanted => _WantedPostsTab(
              key: ValueKey('wanted-$_profileRefreshKey'),
              session: _session,
            ),
            _ProfileTab.posted => _ItemsTab(
              key: ValueKey('posted-$_profileRefreshKey'),
              load: _api.listPostedItems,
              emptyText: 'No items listed yet',
            ),
            _ProfileTab.favorites => _ItemsTab(
              key: ValueKey('favorites-$_profileRefreshKey'),
              load: _api.listFavoriteItems,
              emptyText: 'No favorite items yet',
            ),
            _ProfileTab.reviews => _ReviewsTab(
              reviews: reviews,
              onRetry: () => setState(() => _reviews = _api.getReviews()),
            ),
          },
        ],
      ),
    );
  }
}

enum _ProfileTab { posted, wanted, favorites, reviews }

/// Banner, avatar and actions, laid out like the website's public profile.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.username,
    required this.fullName,
    required this.photoUrl,
    required this.reviews,
    required this.onEditProfile,
    required this.onAddItem,
  });

  final String username;
  final String? fullName;
  final String? photoUrl;
  final Future<ReviewSummary> reviews;
  final VoidCallback onEditProfile;
  final VoidCallback onAddItem;

  static const _bannerHeight = 96.0;
  static const _avatarSize = 92.0;

  @override
  Widget build(BuildContext context) {
    final initial = username.isEmpty ? '?' : username[0].toUpperCase();
    final photo = photoUrl;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.lightPaper,
        borderRadius: BorderRadius.circular(AppSizes.radius),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: _bannerHeight,
                color: AppColors.text,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                child: Stack(
                  children: [
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.recycling, size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Preloved things, new stories.',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      right: -8,
                      bottom: -18,
                      child: Icon(
                        Icons.autorenew,
                        size: 88,
                        color: AppColors.violet.withValues(alpha: .1),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton(
                      onPressed: onEditProfile,
                      child: const Text('Edit profile'),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Add item',
                      onPressed: onAddItem,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.violet,
                        foregroundColor: AppColors.text,
                      ),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          username,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const _ItemSaverBadge(),
                      ],
                    ),
                    if (fullName != null) ...[
                      const SizedBox(height: 2),
                      Text(fullName!, style: const TextStyle(fontSize: 16)),
                    ],
                    FutureBuilder<ReviewSummary>(
                      future: reviews,
                      builder: (context, snapshot) => snapshot.hasData
                          ? Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                snapshot.data!.label,
                                style: const TextStyle(color: AppColors.gray),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: 20,
            top: _bannerHeight - _avatarSize / 2,
            child: Container(
              width: _avatarSize,
              height: _avatarSize,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.lightPaper,
              ),
              child: ClipOval(
                child: photo == null
                    ? _ProfileInitial(initial: initial)
                    : Image.network(
                        photo,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            _ProfileInitial(initial: initial),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileInitial extends StatelessWidget {
  const _ProfileInitial({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.violet,
    child: Center(
      child: Text(
        initial,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 40,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _ItemSaverBadge extends StatelessWidget {
  const _ItemSaverBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.text,
      borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      border: Border.all(color: AppColors.border),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.recycling, size: 14),
        SizedBox(width: 4),
        Text(
          'Item Saver',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _ProfileTabs extends StatelessWidget {
  const _ProfileTabs({required this.selected, required this.onSelected});

  final _ProfileTab selected;
  final ValueChanged<_ProfileTab> onSelected;

  static const _labels = {
    _ProfileTab.posted: 'Posted',
    _ProfileTab.wanted: 'Wanted',
    _ProfileTab.favorites: 'Favorites',
    _ProfileTab.reviews: 'Reviews',
  };

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final entry in _labels.entries)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _TabPill(
              label: entry.value,
              icon: entry.key == _ProfileTab.favorites ? Icons.favorite : null,
              selected: entry.key == selected,
              onTap: () => onSelected(entry.key),
            ),
          ),
      ],
    ),
  );
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.text : AppColors.gray;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.violet : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
    decoration: BoxDecoration(
      color: AppColors.lightPaper,
      borderRadius: BorderRadius.circular(AppSizes.radius),
      border: Border.all(color: AppColors.border, width: 1.5),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 16),
    ),
  );
}

/// The signed-in user's own wanted posts, loaded only when the tab opens.
class _WantedPostsTab extends StatefulWidget {
  const _WantedPostsTab({super.key, required this.session});

  final AppSession session;

  @override
  State<_WantedPostsTab> createState() => _WantedPostsTabState();
}

class _WantedPostsTabState extends State<_WantedPostsTab> {
  late final WantedApi _api = WantedApi(session: widget.session);
  late Future<List<WantedPost>> _posts = _load();

  Future<List<WantedPost>> _load() => _api.fetchWantedPosts(mine: true);

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _open(WantedPost post) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => WantedPostDetailPage(post: post, isOwner: true),
      ),
    );
    if (mounted) setState(() => _posts = _load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<WantedPost>>(
    future: _posts,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return Column(
          children: [
            const _EmptyState('Could not load wanted posts.'),
            TextButton(
              onPressed: () => setState(() => _posts = _load()),
              child: const Text('Try again'),
            ),
          ],
        );
      }
      final posts = snapshot.data ?? const [];
      if (posts.isEmpty) return const _EmptyState('No wanted posts yet');
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: posts.length,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: .62,
        ),
        itemBuilder: (context, index) =>
            _WantedCard(post: posts[index], onTap: () => _open(posts[index])),
      );
    },
  );
}

class _WantedCard extends StatelessWidget {
  const _WantedCard({required this.post, required this.onTap});

  final WantedPost post;
  final VoidCallback onTap;

  static String _label(String value) => value.isEmpty
      ? value
      : value
            .split('_')
            .map(
              (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
            )
            .join(' ');

  @override
  Widget build(BuildContext context) {
    final location = post.location.trim().isEmpty
        ? 'Location not provided'
        : post.location;
    return Material(
      color: AppColors.lightPaper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius),
        side: const BorderSide(color: AppColors.border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: ColoredBox(
                color: AppColors.lightBlue,
                child: Center(
                  child: Transform.rotate(
                    angle: .65,
                    child: const Icon(
                      Icons.push_pin_outlined,
                      size: 40,
                      color: AppColors.violet,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 6,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wanted · ${_label(post.category)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.gray,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      post.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(post.budget) ?? 'Flexible budget',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Text(
                      '$location · ${_label(post.status)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grid of catalogue items for the Posted and Favorites tabs.
class _ItemsTab extends StatefulWidget {
  const _ItemsTab({super.key, required this.load, required this.emptyText});

  final Future<List<CatalogueItem>> Function() load;
  final String emptyText;

  @override
  State<_ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends State<_ItemsTab> {
  final _catalogue = CatalogueApi();
  late Future<List<CatalogueItem>> _items = widget.load();

  @override
  void dispose() {
    _catalogue.close();
    super.dispose();
  }

  void _reload() => setState(() => _items = widget.load());

  Future<void> _open(CatalogueItem item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailPage(itemId: item.id, api: _catalogue),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CatalogueItem>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return Column(
          children: [
            _EmptyState('${snapshot.error}'),
            TextButton(onPressed: _reload, child: const Text('Try again')),
          ],
        );
      }
      final items = snapshot.data ?? const [];
      if (items.isEmpty) return _EmptyState(widget.emptyText);
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: .62,
        ),
        itemBuilder: (context, index) =>
            _ItemCard(item: items[index], onTap: () => _open(items[index])),
      );
    },
  );
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});

  final CatalogueItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = item.photoUrl;
    const placeholder = ColoredBox(
      color: AppColors.lightBlue,
      child: Center(
        child: Icon(Icons.image_outlined, size: 40, color: AppColors.violet),
      ),
    );
    return Material(
      color: AppColors.lightPaper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius),
        side: const BorderSide(color: AppColors.border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: photo == null
                  ? placeholder
                  : Image.network(
                      photo.toString(),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.price,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Text(
                      item.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewsTab extends StatelessWidget {
  const _ReviewsTab({required this.reviews, required this.onRetry});

  final Future<ReviewSummary> reviews;
  final VoidCallback onRetry;

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _date(DateTime date) {
    final local = date.toLocal();
    return '${local.day} ${_months[local.month - 1]} ${local.year}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ReviewSummary>(
    future: reviews,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return Column(
          children: [
            _EmptyState('${snapshot.error}'),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        );
      }
      final list = snapshot.data?.reviews ?? const <ProfileReview>[];
      if (list.isEmpty) return const _EmptyState('No reviews yet');
      return Column(
        children: [
          for (final review in list)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.lightPaper,
                borderRadius: BorderRadius.circular(AppSizes.radius),
                border: Border.all(color: AppColors.border, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          review.reviewer,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (review.createdAt != null)
                        Text(
                          _date(review.createdAt!),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.gray,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    review.stars,
                    semanticsLabel: '${review.rating} out of 5 stars',
                    style: const TextStyle(
                      fontSize: 18,
                      color: AppColors.boardWood,
                    ),
                  ),
                  if (review.comment.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(review.comment),
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );
}
