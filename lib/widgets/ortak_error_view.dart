import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../theme/app_theme.dart';

class OrtakErrorView extends StatelessWidget {
  const OrtakErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = 'Bir sorun oluştu',
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title. $message',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.55),
                  borderRadius: AppRadii.sheetBorder,
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 32,
                  color: colorScheme.error,
                ),
              ),
              const SizedBox(height: AppSpacing.md + 2),
              Text(
                title,
                style: AppTypography.cardTitle(context),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.appColors.mutedText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg + 2),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(AppStrings.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
