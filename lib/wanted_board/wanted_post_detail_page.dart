import 'package:flutter/material.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

class WantedPostDetailPage extends StatelessWidget {
  const WantedPostDetailPage({
    super.key,
    required this.post,
    this.onHomeTap,
    required this.onMessageTap,
    required this.onOffer,
  });

  final WantedPost post;
  final VoidCallback? onHomeTap;
  final VoidCallback onMessageTap;
  final VoidCallback onOffer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: ListView(
        primary: false,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.zero,
        children: [
          CustomTopNav(onLogoTap: onHomeTap),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Back to board'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.violet,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: AppColors.lightPaper,
                        borderRadius: BorderRadius.circular(AppSizes.radius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.title,
                            style: textTheme.headlineMedium?.copyWith(
                              fontSize: 34,
                              color: AppColors.violet,
                            ),
                          ),
                          const SizedBox(height: 24),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final itemWidth = (constraints.maxWidth - 20) / 2;
                              return Wrap(
                                spacing: 20,
                                runSpacing: 20,
                                children: [
                                  SizedBox(
                                    width: itemWidth,
                                    child: _DetailMetric(
                                      label: 'MAX BUDGET',
                                      value: _formatBudget(post.budget),
                                    ),
                                  ),
                                  SizedBox(
                                    width: itemWidth,
                                    child: _DetailMetric(
                                      label: 'LOCATION',
                                      value: post.location.isEmpty
                                          ? 'Not specified'
                                          : post.location,
                                    ),
                                  ),
                                  SizedBox(
                                    width: itemWidth,
                                    child: _DetailMetric(
                                      label: 'POSTED',
                                      value: _postedAge(post.createdAt),
                                    ),
                                  ),
                                  SizedBox(
                                    width: itemWidth,
                                    child: _DetailMetric(
                                      label: 'CATEGORY',
                                      value: _categoryLabel(post.category),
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
                            post.description,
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
                                  post.requesterUsername.isEmpty
                                      ? '?'
                                      : post.requesterUsername[0].toUpperCase(),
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
                                    '@${post.requesterUsername}',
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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 80,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: AppColors.lightPaper,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Row(
                children: [
                  _DetailActionIcon(
                    icon: Icons.chat_bubble_outline,
                    label: 'Messages',
                    onPressed: onMessageTap,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 64,
                      child: FilledButton(
                        onPressed: onOffer,
                        style: FilledButton.styleFrom(
                          textStyle: Theme.of(context).textTheme.titleLarge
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

  static String _categoryLabel(String category) {
    return switch (category) {
      'fashion' => 'Fashion',
      'books' => 'Books & Study',
      'electronics' => 'Electronics',
      'home' => 'Home & Living',
      'skincare' => 'Skincare',
      'kitchen_houseware' => 'Kitchen & Houseware',
      _ => 'Other',
    };
  }

  static String _postedAge(DateTime createdAt) {
    final age = DateTime.now().difference(createdAt);
    if (age.isNegative || age.inMinutes < 1) return 'Just now';
    if (age.inHours < 1) return '${age.inMinutes} min ago';
    if (age.inDays < 1) return '${age.inHours} hr ago';
    if (age.inDays == 1) return '1 day ago';
    if (age.inDays < 7) return '${age.inDays} days ago';
    final weeks = age.inDays ~/ 7;
    if (weeks == 1) return '1 week ago';
    return '$weeks weeks ago';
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
  Widget build(BuildContext context) {
    return SizedBox.square(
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
