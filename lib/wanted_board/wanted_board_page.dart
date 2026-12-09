import 'dart:async' show Timer, unawaited;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yelloved_mobile/chat/chat_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_form.dart';
import 'package:yelloved_mobile/wanted_board/wanted_page_cache.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post_detail_page.dart';
import 'package:yelloved_mobile/widgets/login_required_dialog.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

class WantedBoardPage extends StatefulWidget {
  const WantedBoardPage({
    super.key,
    this.api,
    this.onHomeTap,
    this.initialSearch = '',
    this.initialPost,
  });

  final WantedApi? api;
  final VoidCallback? onHomeTap;
  final String initialSearch;
  final WantedPost? initialPost;

  @override
  State<WantedBoardPage> createState() => _WantedBoardPageState();
}

class _WantedBoardPageState extends State<WantedBoardPage> {
  WantedApi? _api;
  late Future<WantedPostPage> _postsFuture;
  final _contentScrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _search = '';
  String _category = '';
  String _sort = '';
  int _currentPage = 1;
  bool _checkingCreateAccess = false;
  bool _showingCachedPosts = false;
  bool _refreshingCachedPosts = false;
  int _loadGeneration = 0;
  int _searchVersion = 0;
  WantedPostPage? _lastLoadedPage;
  final _pageCache = WantedPageCache();
  final _optimisticallyDeletedPostIds = <String>{};

  static const _pageSize = 12;

  static const _categories = <({String label, String value})>[
    (label: 'All items', value: ''),
    (label: 'Fashion', value: 'fashion'),
    (label: 'Books & Study', value: 'books'),
    (label: 'Electronics', value: 'electronics'),
    (label: 'Home & Living', value: 'home'),
    (label: 'Skincare', value: 'skincare'),
    (label: 'Kitchen & Houseware', value: 'kitchen_houseware'),
    (label: 'Other', value: 'other'),
  ];

  @override
  void initState() {
    super.initState();
    _search = widget.initialSearch.trim();
    _searchController.text = _search;
    if (widget.initialPost != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openPostDetail(widget.initialPost!, feedbackContext: context);
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_api != null) return;
    _api = widget.api ?? WantedApi(session: AppSessionScope.of(context));
    _postsFuture = _loadPage();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _contentScrollController.dispose();
    if (widget.api == null) _api?.close();
    super.dispose();
  }

  Future<WantedPostPage> _loadPage() async {
    final generation = ++_loadGeneration;
    final page = _currentPage;
    final search = _search;
    final category = _category;
    final sort = _sort;
    WantedPostPage? cachedPage;
    try {
      cachedPage = await _pageCache.read(
        page: page,
        search: search,
        category: category,
        sort: sort,
      );
    } catch (_) {
      // Cache access is optional; continue to the API if storage is unavailable.
    }
    if (cachedPage != null) {
      if (generation == _loadGeneration) _lastLoadedPage = cachedPage;
      if (mounted) {
        setState(() {
          _showingCachedPosts = true;
          _refreshingCachedPosts = true;
        });
      }
      unawaited(
        _refreshCachedPage(
          generation: generation,
          page: page,
          search: search,
          category: category,
          sort: sort,
        ),
      );
      return cachedPage;
    }

    final result = await _api!.fetchWantedPage(
      page: page,
      search: search,
      category: category,
      sort: sort,
    );
    if (generation == _loadGeneration) _lastLoadedPage = result;
    await _writePageCache(
      page: page,
      search: search,
      category: category,
      sort: sort,
      result: result,
    );
    if (mounted && generation == _loadGeneration) {
      setState(() {
        _showingCachedPosts = false;
        _refreshingCachedPosts = false;
      });
    }
    return result;
  }

  Future<void> _refreshCachedPage({
    required int generation,
    required int page,
    required String search,
    required String category,
    required String sort,
  }) async {
    try {
      final result = await _api!.fetchWantedPage(
        page: page,
        search: search,
        category: category,
        sort: sort,
      );
      if (generation == _loadGeneration) _lastLoadedPage = result;
      await _writePageCache(
        page: page,
        search: search,
        category: category,
        sort: sort,
        result: result,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _showingCachedPosts = false;
        _refreshingCachedPosts = false;
        _postsFuture = Future.value(result);
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _refreshingCachedPosts = false);
      }
    }
  }

  Future<void> _writePageCache({
    required int page,
    required String search,
    required String category,
    required String sort,
    required WantedPostPage result,
  }) async {
    try {
      await _pageCache.write(
        page: page,
        search: search,
        category: category,
        sort: sort,
        value: result,
      );
    } catch (_) {
      // Cache failures should never prevent fresh API data from rendering.
    }
  }

  Future<void> _refresh() async {
    final future = _loadPage();
    setState(() {
      _postsFuture = future;
    });
    await future;
  }

  Future<void> _reloadAfterMutation({bool firstPage = false}) async {
    if (firstPage) _currentPage = 1;
    var future = _loadPage();
    setState(() {
      _postsFuture = future;
    });
    var page = await future;
    if (page.results.isEmpty && _currentPage > 1) {
      _currentPage--;
      future = _loadPage();
      setState(() {
        _postsFuture = future;
      });
      page = await future;
    }
  }

  void _goToPage(int page) {
    if (page < 1 || page == _currentPage) return;
    _searchDebounce?.cancel();
    setState(() {
      _currentPage = page;
      _postsFuture = _loadPage();
    });
    if (_contentScrollController.hasClients) {
      _contentScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  void _submitSearch(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query == _search) return;
    final previousPage = _lastLoadedPage;
    final searchVersion = ++_searchVersion;
    setState(() {
      _search = query;
      _currentPage = 1;
      _postsFuture = _loadPage().catchError((Object error) {
        if (mounted && searchVersion == _searchVersion) {
          _showSearchError(hasPreviousResults: previousPage != null);
          if (previousPage != null) return previousPage;
        }
        throw error;
      });
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim() == _search) return;
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => _submitSearch(value),
    );
  }

  void _showSearchError({required bool hasPreviousResults}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            hasPreviousResults
                ? 'Search failed. Your previous results are still shown.'
                : 'Could not load wanted posts. Check your connection.',
          ),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              final future = _loadPage();
              setState(() {
                _postsFuture = future;
              });
            },
          ),
        ),
      );
  }

  void _selectCategory(String value) {
    _searchDebounce?.cancel();
    setState(() {
      _category = value;
      _currentPage = 1;
      _postsFuture = _loadPage();
    });
  }

  void _toggleSort() {
    _searchDebounce?.cancel();
    setState(() {
      _sort = switch (_sort) {
        '' => 'budget_asc',
        'budget_asc' => 'budget_desc',
        _ => '',
      };
      _currentPage = 1;
      _postsFuture = _loadPage();
    });
  }

  Future<void> _showCreateForm() async {
    if (_checkingCreateAccess) return;
    final session = AppSessionScope.of(context);
    if (!session.isAuthenticated) {
      await _showLoginRequired(action: 'membuat wanted post');
      return;
    }

    setState(() => _checkingCreateAccess = true);
    try {
      // Only show the form after the API confirms this user can create posts.
      final options = await _api!.fetchCreateOptions();
      if (!mounted) return;
      setState(() => _checkingCreateAccess = false);
      final created = await showModalBottomSheet<WantedPost>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.paper,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) => _WantedPostForm(api: _api!, options: options),
      );
      if (created != null && mounted) {
        await _reloadAfterMutation(firstPage: true);
        _showInfo('Wanted post created!');
      }
    } catch (error) {
      if (!mounted) return;
      if (error is WantedApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        session.signOut();
        await _showLoginRequired(action: 'membuat wanted post');
      } else {
        _showInfo('Could not prepare the post form: $error');
      }
    } finally {
      if (mounted) setState(() => _checkingCreateAccess = false);
    }
  }

  Future<void> _showLoginRequired({required String action}) async {
    final shouldLogin = await showDialog<bool>(
      context: context,
      builder: (_) => LoginRequiredDialog(action: action),
    );
    if (shouldLogin == true && mounted) {
      await Navigator.pushNamed<void>(context, '/account');
    }
  }

  Future<void> _openPostDetail(
    WantedPost post, {
    required BuildContext feedbackContext,
  }) async {
    final isOwner = _isOwnedPost(post);
    final deleted = await Navigator.of(feedbackContext, rootNavigator: true)
        .push<bool>(
          MaterialPageRoute<bool>(
            builder: (detailContext) => WantedPostDetailPage(
              post: post,
              isOwner: isOwner,
              onHomeTap: () {
                Navigator.of(
                  detailContext,
                  rootNavigator: true,
                ).popUntil((route) => route.isFirst);
                widget.onHomeTap?.call();
              },
              onMessageTap: isOwner
                  ? null
                  : () => Navigator.push<void>(
                      detailContext,
                      MaterialPageRoute<void>(builder: (_) => const ChatPage()),
                    ),
              onOffer: isOwner
                  ? null
                  : () => _showOfferForm(post, feedbackContext: detailContext),
              onEdit: isOwner
                  ? (current) =>
                        _showEditForm(current, feedbackContext: detailContext)
                  : null,
              onDelete: isOwner
                  ? (current) => _deleteWantedPost(
                      current,
                      feedbackContext: detailContext,
                    )
                  : null,
            ),
          ),
        );
    if (isOwner && mounted && deleted != true) {
      await _reloadAfterMutation(firstPage: deleted == true);
    }
  }

  bool _isOwnedPost(WantedPost post) {
    final profile = AppSessionScope.of(context).profile;
    if (profile == null) return false;
    final rawId = profile['id'] ?? profile['user_id'];
    final currentUserId = int.tryParse(rawId?.toString() ?? '');
    if (currentUserId != null) return currentUserId == post.requester;
    final username = profile['username']?.toString().trim().toLowerCase();
    return username != null &&
        username.isNotEmpty &&
        username == post.requesterUsername.trim().toLowerCase();
  }

  Future<WantedPost?> _showEditForm(
    WantedPost post, {
    required BuildContext feedbackContext,
  }) async {
    final session = AppSessionScope.of(context);
    if (!session.isAuthenticated) {
      await _showLoginRequired(action: 'mengedit wanted post');
      return null;
    }
    final updated = await showModalBottomSheet<WantedPost>(
      context: feedbackContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _WantedPostEditForm(
        api: _api!,
        post: post,
        onLoginRequired: () async {
          if (!mounted) return;
          session.signOut();
          await _showLoginRequired(action: 'mengedit wanted post');
        },
      ),
    );
    if (updated != null && mounted && feedbackContext.mounted) {
      ScaffoldMessenger.of(feedbackContext)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Wanted post updated.')));
    }
    return updated;
  }

  Future<bool> _deleteWantedPost(
    WantedPost post, {
    required BuildContext feedbackContext,
  }) async {
    final confirm = await showDialog<bool>(
      context: feedbackContext,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.lightPaper,
        title: Row(
          children: [
            const Expanded(child: Text('Delete wanted post?')),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(dialogContext, false),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        content: Text(
          '“${post.title}” will be permanently deleted. This action cannot be undone.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirm != true) return false;
    setState(() => _optimisticallyDeletedPostIds.add(post.id));
    unawaited(Future<void>.delayed(Duration.zero, () => _completeDelete(post)));
    return true;
  }

  Future<void> _completeDelete(WantedPost post) async {
    try {
      await _api!.deleteWanted(post.id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _optimisticallyDeletedPostIds.remove(post.id));
      if (error is WantedApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        AppSessionScope.of(context).signOut();
        await _showLoginRequired(action: 'menghapus wanted post');
      } else {
        _showInfo('Could not delete wanted post: $error');
      }
      unawaited(_reloadAfterMutation().catchError((_) {}));
      return;
    }

    if (!mounted) return;
    try {
      await _pageCache.removePost(post.id);
    } catch (_) {
      // Cache cleanup is optional; keep the card hidden while refreshing.
    }
    try {
      await _reloadAfterMutation();
      if (mounted) {
        setState(() => _optimisticallyDeletedPostIds.remove(post.id));
      }
      if (mounted) _showInfo('Wanted post deleted.');
    } catch (error) {
      if (mounted) {
        setState(() => _optimisticallyDeletedPostIds.remove(post.id));
        _showInfo('Post deleted, but the board could not refresh: $error');
      }
    }
  }

  Future<void> _showOfferForm(
    WantedPost post, {
    required BuildContext feedbackContext,
  }) async {
    final session = AppSessionScope.of(context);
    if (!session.isAuthenticated) {
      await _showLoginRequired(action: 'mengirim offer');
      return;
    }

    final message = await showModalBottomSheet<String>(
      context: feedbackContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => WantedOfferForm(
        post: post,
        api: _api!,
        draftOwnerId: _draftOwnerId(session.profile),
        onLoginRequired: () async {
          if (!mounted) return;
          session.signOut();
          await _showLoginRequired(action: 'mengirim offer');
        },
      ),
    );

    if (message != null && mounted && feedbackContext.mounted) {
      ScaffoldMessenger.of(feedbackContext)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String _draftOwnerId(Map<String, dynamic>? profile) {
    final id = profile?['id'] ?? profile?['user_id'];
    if (id != null) return id.toString();
    final username = profile?['username']?.toString().trim();
    return username == null || username.isEmpty ? 'current-account' : username;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          CustomTopNav(onLogoTap: widget.onHomeTap),
          Expanded(
            child: FutureBuilder<WantedPostPage>(
              future: _postsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _StatusView(
                    message: 'Unable to load wanted posts.',
                    actionLabel: 'Retry',
                    onAction: _refresh,
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        ...ScrollConfiguration.of(context).dragDevices,
                        PointerDeviceKind.mouse,
                      },
                    ),
                    child: _buildContent(snapshot.data!),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(WantedPostPage page) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth.clamp(0.0, 1280.0).toDouble();
        return Center(
          child: SizedBox(
            width: contentWidth,
            child: ListView(
              controller: _contentScrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Wanted Board',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Can't find what you're looking for? Pin it on the board!",
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontSize: 12,
                                  height: 1.2,
                                  fontWeight: FontWeight.w400,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox.square(
                      dimension: 52,
                      child: FilledButton(
                        onPressed: _checkingCreateAccess
                            ? null
                            : _showCreateForm,
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: _checkingCreateAccess
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.push_pin_outlined, size: 24),
                      ),
                    ),
                  ],
                ),
                if (_showingCachedPosts) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lightBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _refreshingCachedPosts
                          ? 'Showing saved posts while checking for updates.'
                          : 'Offline mode — showing saved posts.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.violet,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: _onSearchChanged,
                        onSubmitted: _submitSearch,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: AppColors.lightPaper,
                          hintText: 'Find a wanted post...',
                          prefixIcon: const Icon(
                            Icons.search,
                            color: AppColors.violet,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusPill,
                            ),
                            borderSide: const BorderSide(
                              color: AppColors.violet,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusPill,
                            ),
                            borderSide: const BorderSide(
                              color: AppColors.violet,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusPill,
                            ),
                            borderSide: const BorderSide(
                              color: AppColors.violet,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: _sort == ''
                          ? 'Sort by budget'
                          : _sort == 'budget_asc'
                          ? 'Budget: low to high'
                          : 'Budget: high to low',
                      onPressed: _toggleSort,
                      icon: const Icon(Icons.swap_vert),
                      style: IconButton.styleFrom(
                        foregroundColor: AppColors.violet,
                        backgroundColor: AppColors.lightPaper,
                        side: const BorderSide(color: AppColors.violet),
                        fixedSize: const Size(54, 54),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final selected = _category == category.value;
                      return ChoiceChip(
                        label: Text(category.label),
                        selected: selected,
                        onSelected: (_) => _selectCategory(category.value),
                        showCheckmark: false,
                        backgroundColor: AppColors.lightPaper,
                        selectedColor: AppColors.violet,
                        side: const BorderSide(color: AppColors.violet),
                        shape: const StadiumBorder(),
                        labelStyle: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: selected
                                  ? AppColors.text
                                  : AppColors.violet,
                              fontWeight: FontWeight.w600,
                            ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(0, 0.025),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(
                      page.results.map((post) => post.id).join('|'),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildBoard(
                          page.results
                              .where(
                                (post) => !_optimisticallyDeletedPostIds
                                    .contains(post.id),
                              )
                              .take(_pageSize)
                              .toList(),
                        ),
                        if ((page.count / _pageSize).ceil() > 1) ...[
                          const SizedBox(height: 20),
                          _buildPagination(page.count),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBoard(List<WantedPost> posts) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.boardWoodDark,
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.boardWood,
          borderRadius: BorderRadius.circular(AppSizes.radius - 3),
        ),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: AppColors.boardCorkLight,
            borderRadius: BorderRadius.circular(AppSizes.radius - 6),
          ),
          child: CustomPaint(
            painter: const _BoardTexturePainter(),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final columns = width < 900 ? 2 : 4;
                  const crossAxisSpacing = 20.0;
                  final cardWidth =
                      (width - crossAxisSpacing * (columns - 1)) / columns;
                  final cardHeight =
                      (cardWidth < 140 ? 230.0 : 206.0) *
                      MediaQuery.textScalerOf(context).scale(1);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (posts.isEmpty)
                        SizedBox(
                          width: double.infinity,
                          height: cardHeight,
                          child: const _EmptyBoardNote(),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: posts.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: crossAxisSpacing,
                                mainAxisSpacing: 32,
                                childAspectRatio: cardWidth / cardHeight,
                              ),
                          itemBuilder: (context, index) {
                            final post = posts[index];
                            final isOwner = _isOwnedPost(post);
                            return _WantedCard(
                              post: post,
                              noteIndex: index,
                              isOwner: isOwner,
                              onTap: () => _openPostDetail(
                                post,
                                feedbackContext: context,
                              ),
                              onPrimaryAction: isOwner
                                  ? () => _openPostDetail(
                                      post,
                                      feedbackContext: context,
                                    )
                                  : () => _showOfferForm(
                                      post,
                                      feedbackContext: context,
                                    ),
                            );
                          },
                        ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        height: cardHeight,
                        child: _PinInvitation(onTap: _showCreateForm),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPagination(int count) {
    final totalPages = (count / _pageSize).ceil();
    final visiblePages = <int>[];
    if (totalPages <= 5) {
      visiblePages.addAll(List.generate(totalPages, (index) => index + 1));
    } else {
      final start = (_currentPage - 1).clamp(2, totalPages - 3).toInt();
      visiblePages.addAll([1, start, start + 1, start + 2, totalPages]);
    }

    final controls = <Widget>[
      _PaginationButton(
        icon: Icons.arrow_back,
        label: 'Previous page',
        selected: false,
        onPressed: _currentPage > 1 ? () => _goToPage(_currentPage - 1) : null,
      ),
    ];
    int? previousPage;
    for (final page in visiblePages) {
      if (previousPage != null && page - previousPage > 1) {
        controls.add(
          const SizedBox(
            width: 28,
            child: Text('…', textAlign: TextAlign.center),
          ),
        );
      }
      controls.add(
        _PaginationButton(
          label: '$page',
          selected: page == _currentPage,
          onPressed: page == _currentPage ? null : () => _goToPage(page),
        ),
      );
      previousPage = page;
    }
    controls.add(
      _PaginationButton(
        icon: Icons.arrow_forward,
        label: 'Next page',
        selected: false,
        onPressed: _currentPage < totalPages
            ? () => _goToPage(_currentPage + 1)
            : null,
      ),
    );
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: controls,
      ),
    );
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PaginationButton extends StatelessWidget {
  const _PaginationButton({
    this.icon,
    this.label,
    required this.selected,
    required this.onPressed,
  });

  final IconData? icon;
  final String? label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = const CircleBorder();
    final style = selected
        ? FilledButton.styleFrom(
            backgroundColor: AppColors.violet,
            foregroundColor: AppColors.text,
            padding: EdgeInsets.zero,
            shape: shape,
          )
        : OutlinedButton.styleFrom(
            foregroundColor: AppColors.violet,
            padding: EdgeInsets.zero,
            side: BorderSide(
              color: onPressed == null ? AppColors.gray : AppColors.violet,
            ),
            shape: shape,
          );
    return SizedBox.square(
      dimension: 44,
      child: selected
          ? FilledButton(
              onPressed: onPressed,
              style: style,
              child: icon == null ? Text(label!) : Icon(icon, size: 18),
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: style,
              child: icon == null ? Text(label!) : Icon(icon, size: 18),
            ),
    );
  }
}

class _EmptyBoardNote extends StatelessWidget {
  const _EmptyBoardNote();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          'No wanted posts yet.\nBe the first to pin one!',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppColors.violet.withValues(alpha: .72)),
        ),
      ),
    );
  }
}

class _PinInvitation extends StatelessWidget {
  const _PinInvitation({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedPinBorder(),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.violet,
          backgroundColor: Colors.white.withValues(alpha: .16),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          textStyle: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.push_pin_outlined,
              size: 27,
              color: AppColors.violet.withValues(alpha: .8),
            ),
            const SizedBox(height: 8),
            const Text('Pin yours here', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _DashedPinBorder extends CustomPainter {
  const _DashedPinBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(20)),
      );
    final paint = Paint()
      ..color = AppColors.violet.withValues(alpha: .86)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + 8).clamp(0.0, metric.length).toDouble();
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + 6;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPinBorder oldDelegate) => false;
}

Widget _wantedFormLabel(
  BuildContext context,
  String label, {
  required bool isRequired,
}) {
  return RichText(
    text: TextSpan(
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: AppColors.violet, fontWeight: FontWeight.w700),
      children: [
        TextSpan(text: label),
        if (isRequired)
          const TextSpan(
            text: ' *',
            style: TextStyle(color: AppColors.error),
          ),
      ],
    ),
  );
}

class _WantedPostForm extends StatefulWidget {
  const _WantedPostForm({required this.api, required this.options});

  final WantedApi api;
  final WantedCreateOptions options;

  @override
  State<_WantedPostForm> createState() => _WantedPostFormState();
}

class _WantedPostFormState extends State<_WantedPostForm> {
  static const _fallbackCategories = <WantedCategory>[
    WantedCategory(value: 'fashion', label: 'Fashion'),
    WantedCategory(value: 'books', label: 'Books & Study'),
    WantedCategory(value: 'electronics', label: 'Electronics'),
    WantedCategory(value: 'home', label: 'Home & Living'),
    WantedCategory(value: 'skincare', label: 'Skincare'),
    WantedCategory(value: 'kitchen_houseware', label: 'Kitchen & Houseware'),
    WantedCategory(value: 'other', label: 'Other'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _budget = TextEditingController();
  final _location = TextEditingController();
  String _category = 'other';
  String? _creationToken;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _budget.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      _creationToken ??= widget.options.creationToken;
      final post = await widget.api.createWanted(
        creationToken: _creationToken!,
        title: _title.text.trim(),
        description: _description.text.trim(),
        budget: _budget.text.trim(),
        category: _category,
        location: _location.text.trim(),
      );
      if (mounted) Navigator.pop(context, post);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Create a wanted post',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add clear details so others can find what you need.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _submitting
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _formField(
                  _title,
                  'Item you are looking for',
                  requiredField: true,
                  maxLength: 50,
                  hintText: 'Example: Study desk lamp',
                ),
                _formField(
                  _description,
                  'What do you need?',
                  maxLines: 3,
                  requiredField: true,
                  maxLength: 500,
                  hintText:
                      'Describe the item, specifications, or details you need.',
                ),
                Builder(
                  builder: (context) {
                    final categories = widget.options.categories.isNotEmpty
                        ? widget.options.categories
                        : _fallbackCategories;
                    final selected =
                        categories.any((item) => item.value == _category)
                        ? _category
                        : 'other';
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _wantedFormLabel(
                            context,
                            'Category',
                            isRequired: true,
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selected,
                            decoration: const InputDecoration(),
                            items: categories
                                .map(
                                  (category) => DropdownMenuItem(
                                    value: category.value,
                                    child: Text(category.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _category = value);
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
                _formField(
                  _budget,
                  'Maximum budget',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: false,
                  ),
                  requiredField: true,
                  numericOnly: true,
                  maxLength: 12,
                  hintText: 'Rp 150000',
                ),
                _formField(
                  _location,
                  'Your location',
                  maxLength: 120,
                  hintText: 'Example: Kukusan or UI Campus',
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Prefilled from your profile address when available. You can edit it for this request.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.gray),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _formField(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    bool requiredField = false,
    TextInputType? keyboardType,
    bool numericOnly = false,
    int? maxLength,
    String? hintText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _wantedFormLabel(context, label, isRequired: requiredField),
          const SizedBox(height: 8),
          TextFormField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            maxLength: maxLength,
            inputFormatters: numericOnly
                ? [FilteringTextInputFormatter.digitsOnly]
                : null,
            decoration: InputDecoration(hintText: hintText),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (requiredField && text.isEmpty) {
                return 'This field is required.';
              }
              if (numericOnly) {
                if (!RegExp(r'^\d+$').hasMatch(text)) {
                  return 'Enter numbers only.';
                }
                if (text.length > 12) return 'Maximum is 12 digits.';
                final amount = int.tryParse(text);
                if (amount == null || amount <= 0) {
                  return 'Enter a budget greater than Rp0.';
                }
              }
              return null;
            },
          ),
        ],
      ),
    );
  }
}

class _WantedPostEditForm extends StatefulWidget {
  const _WantedPostEditForm({
    required this.api,
    required this.post,
    required this.onLoginRequired,
  });

  final WantedApi api;
  final WantedPost post;
  final Future<void> Function() onLoginRequired;

  @override
  State<_WantedPostEditForm> createState() => _WantedPostEditFormState();
}

class _WantedPostEditFormState extends State<_WantedPostEditForm> {
  static const _categories = <({String value, String label})>[
    (value: 'fashion', label: 'Fashion'),
    (value: 'books', label: 'Books & Study'),
    (value: 'electronics', label: 'Electronics'),
    (value: 'home', label: 'Home & Living'),
    (value: 'skincare', label: 'Skincare'),
    (value: 'kitchen_houseware', label: 'Kitchen & Houseware'),
    (value: 'other', label: 'Other'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.post.title);
  late final _description = TextEditingController(
    text: widget.post.description,
  );
  late final _budget = TextEditingController(
    text: _editableBudget(widget.post.budget),
  );
  late final _location = TextEditingController(text: widget.post.location);
  late String _category = widget.post.category;
  bool _submitting = false;

  static String _editableBudget(String? budget) {
    if (budget == null) return '';
    return budget.split('.').first;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _budget.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final title = _title.text.trim();
      final description = _description.text.trim();
      final budget = _budget.text.trim();
      final location = _location.text.trim();
      final updated = await widget.api.updateWanted(
        widget.post.id,
        revision: widget.post.updatedAt,
        title: title == widget.post.title ? null : title,
        description: description == widget.post.description
            ? null
            : description,
        budget: budget == _editableBudget(widget.post.budget) ? null : budget,
        category: _category == widget.post.category ? null : _category,
        location: location == widget.post.location ? null : location,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (error is WantedApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        await widget.onLoginRequired();
        if (mounted) Navigator.pop(context);
      } else if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final categories = _categories.any((item) => item.value == _category)
        ? _categories
        : [..._categories, (value: _category, label: _category)];
    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Update wanted post',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Update the details of the item you are looking for.',
                  ),
                  _editField(
                    _title,
                    'Item you are looking for',
                    requiredField: true,
                    maxLength: 50,
                  ),
                  _editField(
                    _description,
                    'What do you need?',
                    requiredField: true,
                    maxLength: 500,
                    maxLines: 4,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _wantedFormLabel(context, 'Category', isRequired: true),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _category,
                          decoration: const InputDecoration(),
                          items: categories
                              .map(
                                (item) => DropdownMenuItem(
                                  value: item.value,
                                  child: Text(item.label),
                                ),
                              )
                              .toList(),
                          onChanged: _submitting
                              ? null
                              : (value) {
                                  if (value != null) {
                                    setState(() => _category = value);
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                  _editField(
                    _budget,
                    'Maximum budget (Rp)',
                    requiredField: true,
                    numericOnly: true,
                    maxLength: 12,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: false,
                    ),
                  ),
                  _editField(
                    _location,
                    'Preferred meetup location',
                    maxLength: 120,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save changes'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _editField(
    TextEditingController controller,
    String label, {
    bool requiredField = false,
    bool numericOnly = false,
    int? maxLength,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _wantedFormLabel(context, label, isRequired: requiredField),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLength: maxLength,
          maxLines: maxLines,
          keyboardType: keyboardType,
          inputFormatters: numericOnly
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          decoration: const InputDecoration(),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (requiredField && text.isEmpty) {
              return 'This field is required.';
            }
            if (numericOnly &&
                (!RegExp(r'^\d+$').hasMatch(text) || int.tryParse(text) == 0)) {
              return 'Enter a valid amount using digits only.';
            }
            return null;
          },
        ),
      ],
    ),
  );
}

class _WantedCard extends StatefulWidget {
  const _WantedCard({
    required this.post,
    required this.noteIndex,
    required this.isOwner,
    required this.onTap,
    required this.onPrimaryAction,
  });

  final WantedPost post;
  final int noteIndex;
  final bool isOwner;
  final VoidCallback onTap;
  final VoidCallback onPrimaryAction;

  @override
  State<_WantedCard> createState() => _WantedCardState();
}

class _WantedCardState extends State<_WantedCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final titleHeight = MediaQuery.textScalerOf(context).scale(18) * 3.2;
    final noteColor = widget.noteIndex.isEven
        ? AppColors.text
        : AppColors.lightBlue;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                transform: Matrix4.identity()
                  ..translateByDouble(0.0, _hovered ? -5.0 : 0.0, 0.0, 1.0),
                transformAlignment: Alignment.center,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: double.infinity,
                      height: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                      decoration: BoxDecoration(
                        color: noteColor,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 4,
                            offset: Offset(1, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: titleHeight,
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Tooltip(
                                message: widget.post.title,
                                child: Text(
                                  widget.post.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.violet,
                                      ),
                                ),
                              ),
                            ),
                          ),
                          Text(
                            'MAX BUDGET',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontSize: 10,
                                  letterSpacing: 1.2,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.violet,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatBudget(widget.post.budget),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.violet,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 15),
                              const SizedBox(width: 2),
                              Expanded(
                                child: Text(
                                  widget.post.location.isEmpty
                                      ? 'Location not set'
                                      : widget.post.location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: widget.onPrimaryAction,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.violet,
                                foregroundColor: AppColors.text,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              child: Text(
                                widget.isOwner ? 'Manage post' : 'I have it!',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.noteIndex.isEven)
                      const Positioned(
                        top: -11,
                        left: 0,
                        right: 0,
                        child: Center(child: _BoardPin(color: AppColors.error)),
                      )
                    else
                      Positioned(
                        top: -10,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _BoardTape(
                            color:
                                (widget.noteIndex % 4 == 1
                                        ? AppColors.blue
                                        : AppColors.text)
                                    .withValues(alpha: .88),
                          ),
                        ),
                      ),
                    if (widget.isOwner)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Transform.rotate(
                          angle: .08,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.violet,
                                style: BorderStyle.solid,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'YOURS!',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AppColors.violet,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _formatBudget(String? budget) {
    if (budget == null || budget.isEmpty) return 'No budget';
    final digits = budget.split('.').first;
    final grouped = digits.replaceAllMapped(
      RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'Rp $grouped';
  }
}

class _BoardPin extends StatelessWidget {
  const _BoardPin({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x44000000),
            blurRadius: 3,
            offset: Offset(1, 2),
          ),
        ],
      ),
      child: Align(
        alignment: const Alignment(-.35, -.35),
        child: Container(
          width: 4,
          height: 4,
          decoration: const BoxDecoration(
            color: AppColors.lightPaper,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _BoardTape extends StatelessWidget {
  const _BoardTape({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -.035,
      child: Container(
        width: 58,
        height: 22,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoardTexturePainter extends CustomPainter {
  const _BoardTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = AppColors.boardCork;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
      background,
    );

    var row = 0;
    for (var y = 7.0; y < size.height - 5; y += 14) {
      var column = 0;
      final offset = row.isEven ? 0.0 : 7.0;
      for (var x = 7.0 + offset; x < size.width - 5; x += 14) {
        final isLightDot = (row % 3 == 1 && column % 4 == 2);
        final color = isLightDot
            ? const Color(0xFFE8C68F)
            : const Color(0xFF8F6C4A);
        final radius = isLightDot ? 1.15 : 1.35;
        canvas.drawCircle(
          Offset(x, y),
          radius,
          Paint()..color = color.withValues(alpha: isLightDot ? .58 : .56),
        );
        column++;
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant _BoardTexturePainter oldDelegate) => false;
}

class _StatusView extends StatelessWidget {
  const _StatusView({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 100),
        Center(child: Text(message, textAlign: TextAlign.center)),
        const SizedBox(height: 12),
        Center(
          child: FilledButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.refresh),
            label: Text(actionLabel),
          ),
        ),
      ],
    );
  }
}
