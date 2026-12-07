import 'package:flutter/material.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

class CataloguePhoto extends StatelessWidget {
  const CataloguePhoto({
    super.key,
    required this.photoUrl,
    this.fit = BoxFit.cover,
  });

  final Uri? photoUrl;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: AppColors.text,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: AppColors.violet,
          semanticLabel: 'Foto tidak tersedia',
        ),
      ),
    );
    final url = photoUrl;
    if (url == null || url.path.endsWith('.svg')) return fallback;

    return Image.network(
      url.toString(),
      fit: fit,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stack) => fallback,
    );
  }
}

class CatalogueMessage extends StatelessWidget {
  const CatalogueMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.lightYellow,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, color: AppColors.violet, size: 28),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(detail, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}
