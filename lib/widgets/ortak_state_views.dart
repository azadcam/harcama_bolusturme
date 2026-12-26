import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Ortak boş durum bileşeni: açıklayıcı ikon, Türkçe başlık/alt metin ve
/// isteğe bağlı bir sonraki adım aksiyon butonu içerir.
class OrtakEmptyState extends StatelessWidget {
  const OrtakEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.add_rounded,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final resolvedAction =
        action ??
        (actionLabel != null && onAction != null
            ? FilledButton.icon(
                onPressed: onAction,
                icon: Icon(actionIcon, size: 18),
                label: Text(actionLabel!),
              )
            : null);

    return Semantics(
      container: true,
      label: '$title. $subtitle',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl + AppSpacing.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: AppRadii.sheetBorder,
                ),
                child: Icon(icon, size: 36, color: colorScheme.primary),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                style: AppTypography.cardTitle(context),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.appColors.mutedText,
                ),
                textAlign: TextAlign.center,
              ),
              if (resolvedAction != null) ...[
                const SizedBox(height: AppSpacing.xl),
                resolvedAction,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ana listeler için tutarlı iskelet yükleme (shimmer/pulse) bileşeni.
class OrtakSkeletonLoader extends StatefulWidget {
  const OrtakSkeletonLoader({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  State<OrtakSkeletonLoader> createState() => _OrtakSkeletonLoaderState();
}

class _OrtakSkeletonLoaderState extends State<OrtakSkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;

    return Semantics(
      label: 'Yükleniyor',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final alpha = 0.45 + (_controller.value * 0.4);
          final color = baseColor.withValues(alpha: alpha);

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemCount: widget.itemCount,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 16,
                        width: 160,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: AppRadii.smBorder,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      Container(
                        height: 12,
                        width: 220,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: AppRadii.smBorder,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
