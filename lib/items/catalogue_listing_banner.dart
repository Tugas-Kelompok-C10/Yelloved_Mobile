import 'package:flutter/material.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

class CatalogueListingBanner extends StatelessWidget {
  const CatalogueListingBanner({super.key, required this.onListItem});

  final VoidCallback onListItem;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.lightBlue, AppColors.lightYellow],
        ),
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 540;
            final copy = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Have items you no longer use?',
                    style: textTheme.titleLarge?.copyWith(
                      fontSize: wide ? 28 : 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Give your items a second life and help UI students find what they need.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onListItem,
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_outward, size: 18),
                  label: const Text('List your item'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Free, quick, and exclusively for the UI community.',
                  style: textTheme.bodySmall,
                ),
              ],
            );
            final art = Image.asset(
              'assets/images/catalogue_preloved_stickers.png',
              width: wide ? 225 : 156,
              excludeFromSemantics: true,
            );

            return wide
                ? Row(
                    children: [
                      Expanded(child: copy),
                      const SizedBox(width: 20),
                      art,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      copy,
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight, child: art),
                    ],
                  );
          },
        ),
      ),
    );
  }
}
