import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/matching_suggestions_page.dart';
import 'package:yelloved_mobile/item_matching/offer_my_item_sheet.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

class WantedPostDetailPage extends StatefulWidget {
  const WantedPostDetailPage({
    super.key,
    required this.post,
    this.onHomeTap,
    this.isOwner = false,
    this.onMessageTap,
    this.onOffer,
    this.onEdit,
    this.onDelete,
  });

  final WantedPost post;
  final VoidCallback? onHomeTap;
  final bool isOwner;
  final VoidCallback? onMessageTap;
  final VoidCallback? onOffer;
  final Future<WantedPost?> Function(WantedPost post)? onEdit;
  final Future<bool> Function(WantedPost post)? onDelete;

  @override
  State<WantedPostDetailPage> createState() => _WantedPostDetailPageState();
}

class _WantedPostDetailPageState extends State<WantedPostDetailPage> {
  late WantedPost _post = widget.post;

  Future<void> _edit() async {
    final updated = await widget.onEdit?.call(_post);
    if (updated != null && mounted) setState(() => _post = updated);
  }

  Future<void> _delete() async {
    final deleted = await widget.onDelete?.call(_post) ?? false;
    if (deleted && mounted) Navigator.pop(context, true);
  }

  // Item matching: items that fit this post (owner only).
  void _findMatches() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            MatchSuggestionsPage.forWanted(wantedId: _post.id, title: _post.title),
      ),
    );
  }

  // Item matching: offer one of the user's own listed items (non-owner).
  Future<void> _offerMyItem() async {
    if (!AppSessionScope.of(context).isAuthenticated) {
      await Navigator.of(context).pushNamed<void>('/account');
      return;
    }
    final sent = await showOfferMyItemSheet(
      context,
      wantedId: _post.id,
      wantedTitle: _post.title,
    );
    if (sent && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Offer sent.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.zero,
          children: [
            CustomTopNav(onLogoTap: widget.onHomeTap),
            Padding(
              padding: EdgeInsets.fromLTRB(
                constraints.maxWidth < 600 ? 16 : 32,
                16,
                constraints.maxWidth < 600 ? 16 : 32,
                24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Back'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.violet,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.all(
                          constraints.maxWidth < 600 ? 20 : 40,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.lightPaper,
                          borderRadius: BorderRadius.circular(AppSizes.radius),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _post.title,
                              style: textTheme.headlineMedium?.copyWith(
                                fontSize: constraints.maxWidth < 600 ? 34 : 42,
                                color: AppColors.violet,
                              ),
                            ),
                            const SizedBox(height: 24),
                            LayoutBuilder(
                              builder: (context, innerConstraints) {
                                final columns = innerConstraints.maxWidth >= 900
                                    ? 4
                                    : 2;
                                final itemWidth =
                                    (innerConstraints.maxWidth -
                                        20 * (columns - 1)) /
                                    columns;
                                return Wrap(
                                  spacing: 20,
                                  runSpacing: 20,
                                  children: [
                                    SizedBox(
                                      width: itemWidth,
                                      child: _DetailMetric(
                                        label: 'MAX BUDGET',
                                        value: _formatBudget(_post.budget),
                                      ),
                                    ),
                                    SizedBox(
                                      width: itemWidth,
                                      child: _DetailMetric(
                                        label: 'LOCATION',
                                        value: _post.location.isEmpty
                                            ? 'Not specified'
                                            : _post.location,
                                      ),
                                    ),
                                    SizedBox(
                                      width: itemWidth,
                                      child: _DetailMetric(
                                        label: 'POSTED',
                                        value: _postedAge(_post.createdAt),
                                      ),
                                    ),
                                    SizedBox(
                                      width: itemWidth,
                                      child: _DetailMetric(
                                        label: 'CATEGORY',
                                        value: _categoryLabel(_post.category),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 26),
                            const Divider(color: AppColors.border),
                            const SizedBox(height: 18),
                            Text(
                              'Description',
                              style: textTheme.headlineSmall?.copyWith(
                                color: AppColors.violet,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _post.description,
                              style: textTheme.bodyLarge?.copyWith(height: 1.5),
                            ),
                            const SizedBox(height: 26),
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 25,
                                  backgroundColor: AppColors.blue,
                                  foregroundColor: AppColors.violet,
                                  child: Text(
                                    _post.requesterUsername.isEmpty
                                        ? '?'
                                        : _post.requesterUsername[0]
                                              .toUpperCase(),
                                    style: textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Posted by',
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: AppColors.gray,
                                      ),
                                    ),
                                    Text(
                                      '@${_post.requesterUsername}',
                                      style: textTheme.titleMedium?.copyWith(
                                        color: AppColors.violet,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          constraints: const BoxConstraints(minHeight: 80),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: AppColors.lightPaper,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Row(
                children: widget.isOwner
                    ? [
                        _DetailActionIcon(
                          icon: Icons.auto_awesome_outlined,
                          label: 'Find matching items',
                          onPressed: _findMatches,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: FilledButton.icon(
                              onPressed: _edit,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: OutlinedButton.icon(
                              onPressed: _delete,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Delete'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.violet,
                                side: const BorderSide(color: AppColors.violet),
                              ),
                            ),
                          ),
                        ),
                      ]
                    : [
                        if (widget.onMessageTap != null) ...[
                          _DetailActionIcon(
                            icon: Icons.chat_bubble_outline,
                            label: 'Messages',
                            onPressed: widget.onMessageTap!,
                          ),
                          const SizedBox(width: 12),
                        ],
                        _DetailActionIcon(
                          icon: Icons.inventory_2_outlined,
                          label: 'Offer one of my items',
                          onPressed: _offerMyItem,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 64,
                            child: FilledButton(
                              onPressed: widget.onOffer,
                              style: FilledButton.styleFrom(
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              child: const Text('I have it!'),
                            ),
                          ),
                        ),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _formatBudget(String? budget) {
    if (budget == null || budget.isEmpty) return 'No budget set';
    final digits = budget.split('.').first;
    final grouped = digits.replaceAllMapped(
      RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'Rp $grouped';
  }

  static String _categoryLabel(String category) => switch (category) {
    'fashion' => 'Fashion',
    'books' => 'Books & Study',
    'electronics' => 'Electronics',
    'home' => 'Home & Living',
    'skincare' => 'Skincare',
    'kitchen_houseware' => 'Kitchen & Houseware',
    _ => 'Other',
  };

  static String _postedAge(DateTime createdAt) {
    final age = DateTime.now().difference(createdAt);
    if (age.isNegative || age.inMinutes < 1) return 'Just now';
    if (age.inHours < 1) return '${age.inMinutes} min ago';
    if (age.inDays < 1) return '${age.inHours} hr ago';
    if (age.inDays == 1) return '1 day ago';
    if (age.inDays < 7) return '${age.inDays} days ago';
    final weeks = age.inDays ~/ 7;
    return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
  }
}

class _DetailActionIcon extends StatelessWidget {
  const _DetailActionIcon({
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 64,
    child: IconButton(
      tooltip: label,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: AppColors.violet,
        backgroundColor: AppColors.lightPaper,
        side: const BorderSide(color: AppColors.violet),
        shape: const CircleBorder(),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon, size: 25),
    ),
  );
}

class _DetailMetric extends StatelessWidget {
  const _DetailMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelLarge?.copyWith(
            letterSpacing: 1.1,
            color: AppColors.violet,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: textTheme.titleLarge?.copyWith(
            color: AppColors.violet,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
