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
  String _sort = '';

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
    return _api!.fetchWantedPosts(
      search: _search,
      category: _category,
      sort: _sort,
    );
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

  void _toggleSort() {
    setState(() {
      _sort = switch (_sort) {
        '' => 'budget_asc',
        'budget_asc' => 'budget_desc',
        _ => '',
      };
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
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: _submitSearch,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.lightPaper,
                  hintText: 'Find a wanted post...',
                  prefixIcon: const Icon(Icons.search, color: AppColors.violet),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusPill),
                    borderSide: const BorderSide(color: AppColors.violet),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusPill),
                    borderSide: const BorderSide(color: AppColors.violet),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusPill),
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
                labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? AppColors.text : AppColors.violet,
                  fontWeight: FontWeight.w600,
                ),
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
        const SizedBox(height: 20),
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
      child: CustomPaint(
        painter: const _BoardTexturePainter(),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: posts.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                  childAspectRatio: .68,
                ),
                itemBuilder: (context, index) => _WantedCard(
                  post: posts[index],
                  noteIndex: index,
                  onOffer: () =>
                      _showInfo('Offer flow will be connected next.'),
                ),
              ),
              const SizedBox(height: 18),
              _PinInvitation(
                onTap: () =>
                    _showInfo('Create a wanted post from the web for now.'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PinInvitation extends StatelessWidget {
  const _PinInvitation({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 116,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.push_pin_outlined),
        label: const Text('Pin yours here'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.violet,
          backgroundColor: AppColors.boardCorkLight.withValues(alpha: .32),
          side: const BorderSide(color: AppColors.violet),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSizes.radius),
          ),
          textStyle: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _WantedCard extends StatelessWidget {
  const _WantedCard({
    required this.post,
    required this.noteIndex,
    required this.onOffer,
  });

  final WantedPost post;
  final int noteIndex;
  final VoidCallback onOffer;

  @override
  Widget build(BuildContext context) {
    final noteColor = noteIndex.isEven ? AppColors.text : AppColors.lightBlue;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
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
              Expanded(
                child: Text(
                  post.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.violet,
                  ),
                ),
              ),
              Text(
                'MAX BUDGET',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: AppColors.violet,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formatBudget(post.budget),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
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
                      post.location.isEmpty
                          ? 'Location not set'
                          : post.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onOffer,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.violet,
                    foregroundColor: AppColors.text,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    textStyle: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  child: const Text('I have it!'),
                ),
              ),
            ],
          ),
        ),
        if (noteIndex.isEven)
          const Positioned(
            top: -11,
            left: 0,
            right: 0,
            child: Center(child: _BoardPin()),
          )
        else
          Positioned(
            top: -10,
            left: 0,
            right: 0,
            child: Center(
              child: _BoardTape(
                color: (noteIndex % 4 == 1 ? AppColors.blue : AppColors.text)
                    .withValues(alpha: .85),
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
  const _BoardPin();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 23,
      height: 23,
      decoration: const BoxDecoration(
        color: AppColors.error,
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
          width: 5,
          height: 5,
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
    return Container(width: 58, height: 22, color: color);
  }
}

class _BoardTexturePainter extends CustomPainter {
  const _BoardTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = AppColors.boardWood;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      background,
    );

    final corkRect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
    final cork = Paint()..color = AppColors.boardCork;
    canvas.drawRRect(
      RRect.fromRectAndRadius(corkRect, const Radius.circular(10)),
      cork,
    );

    final woodGrain = Paint()
      ..color = AppColors.boardWoodDark.withValues(alpha: .28)
      ..strokeWidth = 2;
    for (var x = 4.0; x < size.width; x += 18) {
      canvas.drawLine(Offset(x, 0), Offset(x, 8), woodGrain);
      canvas.drawLine(
        Offset(x, size.height - 8),
        Offset(x, size.height),
        woodGrain,
      );
    }

    final grain = Paint()
      ..color = AppColors.boardGrain.withValues(alpha: .55)
      ..strokeWidth = 1.2;
    for (var y = corkRect.top + 8; y < corkRect.bottom; y += 18) {
      for (var x = corkRect.left + 8; x < corkRect.right; x += 22) {
        canvas.drawCircle(Offset(x + (y % 10), y), 1.2, grain);
      }
    }

    final innerBorder = Paint()
      ..color = AppColors.boardWoodDark.withValues(alpha: .45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(corkRect, const Radius.circular(12)),
      innerBorder,
    );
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
