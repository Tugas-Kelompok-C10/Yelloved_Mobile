import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/item_matching.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';
import 'package:yelloved_mobile/item_matching/matching_models.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/catalogue_widgets.dart';
import 'package:yelloved_mobile/items/item_create_page.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_fonts.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_form.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';

const _inset = 16.0;
const _muted = Color(0xFF545343);
const _heading = TextStyle(
  fontFamily: AppFonts.heading,
  fontSize: 20,
  fontWeight: FontWeight.w700,
  color: AppColors.violet,
);

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onCatalogue,
    required this.onWantedBoard,
    this.catalogueApi,
    this.wantedApi,
  });

  final VoidCallback onCatalogue;
  final VoidCallback onWantedBoard;
  final CatalogueApi? catalogueApi;
  final WantedApi? wantedApi;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _catalogue = widget.catalogueApi ?? CatalogueApi();
  WantedApi? _wanted;
  MatchingApi? _matching;
  String? _matchingAuthorization;
  Future<List<({MatchSuggestion match, bool wanted})>>? _matches;
  late Future<List<CatalogueItem>> _freeItems;
  late Future<List<CatalogueItem>> _listings;
  late Future<WantedPostPage> _posts;
  String _area = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = AppSessionScope.of(context);
    if (_wanted == null) {
      _wanted = widget.wantedApi ?? WantedApi(session: session);
      _matching = MatchingApi(session: session, baseUrl: _catalogue.baseUrl);
      _load();
    }
    if (_matchingAuthorization != session.authorizationHeader) {
      _matchingAuthorization = session.authorizationHeader;
      _loadMatches();
    }
  }

  void _load() {
    _freeItems = _catalogue.fetchItems(
      query: '',
      filters: {'listing_type': 'free'},
    );
    _listings = _catalogue.fetchItems(query: '', filters: {});
    _posts = _wanted!.fetchWantedPage(status: 'open');
    // A request can fail before its section scrolls into view. Its builder
    // still receives the original result when mounted.
    _freeItems.ignore();
    _listings.ignore();
    _posts.ignore();
  }

  void _loadMatches() {
    _matches = _matchingAuthorization == null
        ? null
        : _matching!.fetchHomeSuggestions();
    _matches?.ignore();
  }

  Future<void> _refresh() async {
    setState(() {
      _load();
      _loadMatches();
    });
    // Each section displays its own request error and retry action.
    await Future.wait([_freeItems, _listings, _posts, ?_matches])
        .then<void>((_) {}, onError: (Object _) {});
  }

  @override
  void dispose() {
    _matching?.close();
    if (widget.catalogueApi == null) _catalogue.close();
    if (widget.wantedApi == null) _wanted?.close();
    super.dispose();
  }

  Widget _homeMatches() {
    if (_matches == null) {
      return _MatchNotice(
        'Sign in to see your matches.',
        action: TextButton(
          onPressed: _requireSignIn,
          child: const Text('Sign in'),
        ),
      );
    }
    return FutureBuilder(
      key: ValueKey(_matchingAuthorization),
      future: _matches,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _MatchNotice('Finding matches…');
        }
        if (snapshot.hasError) {
          return _MatchNotice(
            'Could not load matches.',
            action: TextButton(
              onPressed: () => setState(_loadMatches),
              child: const Text('Try again'),
            ),
          );
        }
        final matches = snapshot.data!;
        if (matches.isEmpty) {
          return const _MatchNotice(
            'No matches yet. Add a listing or a wanted post to find matches.',
          );
        }
        return Column(
          children: [
            for (final entry in matches.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _MatchNotice(
                  entry.wanted
                      ? '${entry.match.wantedTitle} matches your listing ${entry.match.itemTitle}.'
                      : '${entry.match.itemTitle} matches your wanted post ${entry.match.wantedTitle}.',
                  action: TextButton(
                    onPressed: () => _openMatch(entry.match, entry.wanted),
                    child: Text(entry.wanted ? 'Offer an item' : 'View item'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openMatch(MatchSuggestion match, bool wanted) async {
    if (!wanted) {
      _openItem(match.itemId);
      return;
    }
    final authorization = _matchingAuthorization;
    try {
      final post = await _wanted!.fetchWantedDetail(match.wantedId);
      if (mounted && authorization == _matchingAuthorization) {
        await _offer(post);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the wanted post. Try again.'),
          ),
        );
      }
    }
  }

  Future<bool> _requireSignIn() async {
    final session = AppSessionScope.of(context);
    if (!session.isAuthenticated) {
      await Navigator.of(context).pushNamed<void>('/account');
    }
    return mounted && session.isAuthenticated;
  }

  Future<void> _listItem() async {
    if (!await _requireSignIn() || !mounted) return;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ItemCreatePage(api: _catalogue)),
    );
    if (created != true || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Item listed.')));
    await _refresh();
  }

  void _openItem(int itemId) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ItemDetailPage(
          itemId: itemId,
          api: _catalogue,
          onItemsChanged: () {
            if (mounted) _refresh();
          },
        ),
      ),
    );
  }

  String _areaOf(CatalogueItem item) => item.location.split(',').first.trim();

  Future<void> _chooseArea(List<CatalogueItem> listings) async {
    final areas = <String, String>{};
    for (final item in listings) {
      final area = _areaOf(item);
      if (area.isNotEmpty) areas.putIfAbsent(area.toLowerCase(), () => area);
    }
    final choices = areas.values.toList()..sort();
    final selection = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose a listing area'),
        children: [
          for (final area in ['', ...choices])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, area),
              child: Text(area.isEmpty ? 'All areas' : area),
            ),
        ],
      ),
    );
    if (selection != null && mounted) setState(() => _area = selection);
  }

  Future<void> _offer(WantedPost post) async {
    if (!await _requireSignIn() || !mounted) return;
    final session = AppSessionScope.of(context);
    if (session.profile?['username'] == post.requesterUsername) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You cannot offer on your own post.')),
      );
      return;
    }
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.lightYellow,
      builder: (_) => WantedOfferForm(
        post: post,
        api: _wanted!,
        draftOwnerId: (session.profile?['id'] ??
                session.profile?['user_id'] ??
                session.profile?['username'] ??
                'current-account')
            .toString(),
        onLoginRequired: () async {
          session.signOut();
          if (mounted) await Navigator.of(context).pushNamed<void>('/account');
        },
      ),
    );
    if (message != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = AppSessionScope.of(context);
    final profile = session.isAuthenticated ? session.profile : null;
    final username = profile?['username']?.toString().trim();
    final fullName =
        '${profile?['first_name'] ?? ''} ${profile?['last_name'] ?? ''}'.trim();
    final name = [profile?['name']?.toString().trim(), fullName, username]
        .whereType<String>()
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');

    return ColoredBox(
      color: AppColors.lightPaper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 24, bottom: 40),
              children: [
                _Inset(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Hi there!' : 'Hi, $name',
                        style: _heading.copyWith(fontSize: 26),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        "Here's what's happening around campus.",
                        style: TextStyle(color: _muted),
                      ),
                      const SizedBox(height: 32),
                      _SectionHeading(
                        title: 'Matches for you',
                        action: _HomeLink(
                          'All activity',
                          () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const MatchingPage(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _homeMatches(),
                      const SizedBox(height: 32),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            Expanded(
                              child: _QuickAction(
                                icon: CupertinoIcons.plus_app,
                                title: 'List an item',
                                description: 'Sell, swap, or give away',
                                color: AppColors.text,
                                onTap: _listItem,
                              ),
                            ),
                            Expanded(
                              child: _QuickAction(
                                icon: CupertinoIcons.pin,
                                title: 'Pin a wanted',
                                description: 'Ask the campus',
                                color: AppColors.blue,
                                onTap: widget.onWantedBoard,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                _Inset(
                  child: _SectionHeading(
                    title: 'Free today',
                    icon: Icons.recycling_rounded,
                    action: _HomeLink('See all', widget.onCatalogue),
                  ),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<CatalogueItem>>(
                  future: _freeItems,
                  builder: (context, snapshot) =>
                      _listingRow(snapshot, isFree: true),
                ),
                const SizedBox(height: 32),
                FutureBuilder<List<CatalogueItem>>(
                  future: _listings,
                  builder: (context, snapshot) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Inset(
                        child: _SectionHeading(
                          title: _area.isEmpty
                              ? 'Around campus'
                              : 'Near $_area',
                          action:
                              snapshot.hasData &&
                                  snapshot.data!.any(
                                    (item) => _areaOf(item).isNotEmpty,
                                  )
                              ? OutlinedButton.icon(
                                  onPressed: () => _chooseArea(snapshot.data!),
                                  icon: const Icon(
                                    Icons.location_on_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Change'),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                      color: AppColors.violetLightHover,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _listingRow(snapshot),
                      const SizedBox(height: 8),
                      _Inset(
                        child: _HomeLink(
                          'See all in Catalogue',
                          widget.onCatalogue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                _Inset(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeading(
                        title: 'Wanted by students',
                        action: _HomeLink('Wanted Board', widget.onWantedBoard),
                      ),
                      const SizedBox(height: 12),
                      FutureBuilder<WantedPostPage>(
                        future: _posts,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return _LoadError(
                              'Could not load wanted posts.',
                              _refresh,
                            );
                          }
                          if (!snapshot.hasData) return const _Loading();
                          final posts = snapshot.data!.results.take(8).toList();
                          if (posts.isEmpty) {
                            return const Text('No open wanted posts.');
                          }
                          return _WantedBoard(
                            posts: posts,
                            username: username,
                            onOffer: _offer,
                          );
                        },
                      ),
                      const SizedBox(height: 32),
                      const _WeeklyReceipt(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _listingRow(
    AsyncSnapshot<List<CatalogueItem>> snapshot, {
    bool isFree = false,
  }) {
    if (snapshot.hasError) {
      return _Inset(child: _LoadError('Could not load listings.', _refresh));
    }
    if (!snapshot.hasData) return const _Loading();
    final items = snapshot.data!
        .where(
          (item) =>
              isFree ||
              _area.isEmpty ||
              _areaOf(item).toLowerCase() == _area.toLowerCase(),
        )
        .take(8)
        .toList();
    if (items.isEmpty) {
      return _Inset(
        child: Text(
          isFree ? 'No free listings right now.' : 'No listings in this area.',
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          for (final item in items)
            _ListingCard(
              item: item,
              isFree: isFree,
              onTap: () => _openItem(item.id),
            ),
        ],
      ),
    );
  }
}

class _Inset extends StatelessWidget {
  const _Inset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _inset),
    child: child,
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.action, this.icon});

  final String title;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (icon case final icon?) ...[
        Icon(icon, size: 21),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Semantics(header: true, child: Text(title, style: _heading)),
      ),
      ?action,
    ],
  );
}

class _HomeLink extends StatelessWidget {
  const _HomeLink(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    label: Text(label),
    icon: const Icon(Icons.arrow_forward, size: 16),
    iconAlignment: IconAlignment.end,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );
}

class _MatchNotice extends StatelessWidget {
  const _MatchNotice(this.message, {this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.text,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const Icon(Icons.link, size: 24),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
          ?action,
        ],
      ),
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: AppColors.lightPaper,
              foregroundColor: AppColors.violet,
              radius: 22,
              child: Icon(icon, size: 22),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(description, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.item,
    required this.isFree,
    required this.onTap,
  });

  final CatalogueItem item;
  final bool isFree;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = switch (item.price) {
      'Gratis' => 'Free',
      'Tukar' => 'Exchange',
      _ => item.price,
    };
    return SizedBox(
      width: 148,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CataloguePhoto(photoUrl: item.photoUrl),
                      if (isFree)
                        const Positioned(
                          top: 8,
                          left: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.text,
                              borderRadius: BorderRadius.all(
                                Radius.circular(16),
                              ),
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              child: Text(
                                'FREE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.textScalerOf(context).scale(14) * 2.6,
                ),
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                price,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              _Location(item.location),
            ],
          ),
        ),
      ),
    );
  }
}

class _Location extends StatelessWidget {
  const _Location(this.location);

  final String location;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.location_on_outlined, size: 14, color: _muted),
      const SizedBox(width: 3),
      Expanded(
        child: Text(
          location.isEmpty ? 'Location not set' : location,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
      ),
    ],
  );
}

class _WantedBoard extends StatelessWidget {
  const _WantedBoard({
    required this.posts,
    required this.username,
    required this.onOffer,
  });

  final List<WantedPost> posts;
  final String? username;
  final ValueChanged<WantedPost> onOffer;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.boardWood,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x30320C35),
          blurRadius: 13,
          offset: Offset(0, 7),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: ColoredBox(
          color: AppColors.boardCork,
          child: CustomPaint(
            painter: const _CorkTexture(),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 18),
              child: Row(
                spacing: 16,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, post) in posts.indexed)
                    _WantedNote(
                      post: post,
                      taped: index.isOdd,
                      onOffer: post.requesterUsername == username
                          ? null
                          : () => onOffer(post),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _WantedNote extends StatelessWidget {
  const _WantedNote({
    required this.post,
    required this.taped,
    required this.onOffer,
  });

  final WantedPost post;
  final bool taped;
  final VoidCallback? onOffer;

  @override
  Widget build(BuildContext context) {
    final digits = post.budget?.split('.').first;
    final budget = digits?.replaceAllMapped(
      RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return SizedBox(
      width: 174,
      child: Transform.rotate(
        angle: taped ? .02 : -.025,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: taped ? AppColors.lightBlue : AppColors.text,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x24320C35),
                    blurRadius: 5,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      post.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (budget != null && budget.isNotEmpty) ...[
                      const Text(
                        'MAX BUDGET',
                        style: TextStyle(
                          fontFamily: AppFonts.heading,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Rp $budget',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ] else
                      const Text(
                        'No budget set',
                        style: TextStyle(fontSize: 12),
                      ),
                    const SizedBox(height: 5),
                    _Location(post.location),
                    if (onOffer != null) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: onOffer,
                        child: const Text('I have it!'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned(
              top: -6,
              child: Container(
                width: taped ? 62 : 15,
                height: taped ? 14 : 15,
                decoration: BoxDecoration(
                  color: taped
                      ? AppColors.blue.withValues(alpha: .88)
                      : AppColors.error,
                  borderRadius: BorderRadius.circular(taped ? 1 : 10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyReceipt extends StatelessWidget {
  const _WeeklyReceipt();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.blue,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: ClipPath(
        clipper: const _ReceiptEdge(),
        child: ColoredBox(
          color: AppColors.lightPaper,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 32),
            child: Column(
              children: [
                const Icon(CupertinoIcons.heart, size: 24),
                const SizedBox(height: 10),
                const Text(
                  'YELLOVED',
                  style: TextStyle(
                    fontFamily: AppFonts.heading,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'UI CAMPUS · THIS WEEK',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    color: _muted,
                    letterSpacing: 1,
                  ),
                ),
                const Divider(height: 24),
                for (final label in const [
                  'ITEMS REHOMED',
                  'WANTEDS MATCHED',
                  'GIVEN AWAY FREE',
                  'WASTE AVOIDED',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: const TextStyle(
                              fontFamily: AppFonts.heading,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Text('—', semanticsLabel: 'Unavailable'),
                      ],
                    ),
                  ),
                const Divider(height: 24),
                const Text(
                  'Weekly stats are unavailable.',
                  style: TextStyle(fontSize: 12, color: _muted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _CorkTexture extends CustomPainter {
  const _CorkTexture();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.boardGrain;
    for (var y = 7.0; y < size.height; y += 12) {
      for (var x = 6.0; x < size.width; x += 14) {
        canvas.drawCircle(Offset(x + (y % 5), y), .9, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CorkTexture oldDelegate) => false;
}

class _ReceiptEdge extends CustomClipper<Path> {
  const _ReceiptEdge();

  @override
  Path getClip(Size size) {
    const teeth = 10;
    final step = size.width / (teeth * 2);
    final path = Path()..moveTo(0, 0);
    for (var i = 1; i <= teeth * 2; i++) {
      path.lineTo(i * step, i.isOdd ? 7 : 0);
    }
    path.lineTo(size.width, size.height);
    for (var i = teeth * 2 - 1; i >= 0; i--) {
      path.lineTo(i * step, size.height - (i.isOdd ? 7 : 0));
    }
    return path..close();
  }

  @override
  bool shouldReclip(_ReceiptEdge oldClipper) => false;
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(18),
    child: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Loading Home listings'),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError(this.message, this.onRetry);

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 6,
    children: [
      Text(message),
      TextButton(onPressed: onRetry, child: const Text('Try again')),
    ],
  );
}
