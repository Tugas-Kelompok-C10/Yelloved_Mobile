import 'package:flutter/material.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

class WantedBoardPage extends StatefulWidget {
  const WantedBoardPage({super.key, this.api});

  final WantedApi? api;

  @override
  State<WantedBoardPage> createState() => _WantedBoardPageState();
}

class _WantedBoardPageState extends State<WantedBoardPage> {
  WantedApi? _api;
  late Future<List<WantedPost>> _postsFuture;
  final _searchController = TextEditingController();
  String _search = '';
  String _category = '';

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_api != null) return;
    _api = widget.api ?? WantedApi();
    _postsFuture = _loadPosts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.api == null) _api?.close();
    super.dispose();
  }

  Future<List<WantedPost>> _loadPosts() {
    return _api!.fetchWantedPosts(search: _search, category: _category);
  }

  Future<void> _refresh() async {
    final future = _loadPosts();
    setState(() => _postsFuture = future);
    await future;
  }

  void _submitSearch(String value) {
    setState(() {
      _search = value.trim();
      _postsFuture = _loadPosts();
    });
  }

  void _selectCategory(String value) {
    setState(() {
      _category = value;
      _postsFuture = _loadPosts();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          const CustomTopNav(),
          Expanded(
            child: FutureBuilder<List<WantedPost>>(
              future: _postsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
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
                  child: _buildContent(snapshot.data ?? const <WantedPost>[]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(List<WantedPost> posts) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      children: [
        Text('Wanted Board', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          "Can't find what you're looking for? Pin it on the board!",
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () =>
                _showInfo('Create a wanted post from the web for now.'),
            icon: const Icon(Icons.push_pin_outlined),
            label: const Text('Pin yours'),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onSubmitted: _submitSearch,
          decoration: InputDecoration(
            hintText: 'Find a wanted post...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Search',
              onPressed: () => _submitSearch(_searchController.text),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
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
              return ChoiceChip(
                label: Text(category.label),
                selected: _category == category.value,
                onSelected: (_) => _selectCategory(category.value),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        if (posts.isEmpty)
          const SizedBox(
            height: 220,
            child: Center(child: Text('No wanted posts found.')),
          )
        else
          _buildBoard(posts),
        const SizedBox(height: 24),
        _buildFooter(),
      ],
    );
  }

  Widget _buildBoard(List<WantedPost> posts) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.boardWood,
        borderRadius: BorderRadius.circular(AppSizes.radius),
        border: Border.all(color: AppColors.boardWoodDark, width: 3),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: posts.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: .72,
        ),
        itemBuilder: (context, index) => _WantedCard(
          post: posts[index],
          onOffer: () => _showInfo('Offer flow will be connected next.'),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: const BoxDecoration(gradient: AppColors.gradient),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Yelloved',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: AppColors.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Made for UI students · Sustainable living, one preloved item at a time.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.text),
          ),
        ],
      ),
    );
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _WantedCard extends StatelessWidget {
  const _WantedCard({required this.post, required this.onOffer});

  final WantedPost post;
  final VoidCallback onOffer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lightPaper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              post.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            'MAX BUDGET',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.gray),
          ),
          Text(
            _formatBudget(post.budget),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.violet,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 14),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  post.location.isEmpty ? 'Location not set' : post.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onOffer,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                textStyle: Theme.of(context).textTheme.labelLarge,
              ),
              child: const Text('I have it!'),
            ),
          ),
        ],
      ),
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
