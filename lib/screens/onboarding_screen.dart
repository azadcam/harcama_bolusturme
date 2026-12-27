import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/ortak_logo.dart';
import '../widgets/status_badge.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onCompleted});

  final VoidCallback onCompleted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _currentIndex = 0;

  static const int _pageCount = 3;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleNextOrStart() {
    if (_currentIndex >= _pageCount - 1) {
      widget.onCompleted();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLastPage = _currentIndex == _pageCount - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const OrtakLogo(size: 32),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    AppStrings.appName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const ValueKey('onboarding-skip-button'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: widget.onCompleted,
                    child: const Text(AppStrings.onboardingSkip),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) => setState(() => _currentIndex = index),
                children: const [
                  _OnboardingStepPage(
                    stepIndex: 0,
                    title: AppStrings.onboardingStep1Title,
                    subtitle: AppStrings.onboardingStep1Subtitle,
                  ),
                  _OnboardingStepPage(
                    stepIndex: 1,
                    title: AppStrings.onboardingStep2Title,
                    subtitle: AppStrings.onboardingStep2Subtitle,
                  ),
                  _OnboardingStepPage(
                    stepIndex: 2,
                    title: AppStrings.onboardingStep3Title,
                    subtitle: AppStrings.onboardingStep3Subtitle,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.xl,
                AppSpacing.xl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pageCount, (index) {
                      final active = index == _currentIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                        ),
                        height: 8,
                        width: active ? 24 : 8,
                        decoration: BoxDecoration(
                          color: active
                              ? colorScheme.primary
                              : context.appColors.subtleBorder,
                          borderRadius: AppRadii.pillBorder,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    key: const ValueKey('onboarding-next-button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _handleNextOrStart,
                    child: Text(
                      isLastPage
                          ? AppStrings.onboardingStart
                          : AppStrings.onboardingNext,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingStepPage extends StatelessWidget {
  const _OnboardingStepPage({
    required this.stepIndex,
    required this.title,
    required this.subtitle,
  });

  final int stepIndex;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xxl,
          vertical: AppSpacing.lg,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildVisual(context),
              const SizedBox(height: AppSpacing.xxl),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: appColors.mutedText,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisual(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;

    return switch (stepIndex) {
      0 => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OrtakLogo(size: 84, showSurfaceDisc: true),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  OrtakStatusBadge(
                    icon: Icons.groups_rounded,
                    label: AppStrings.navGroups,
                    tone: OrtakBadgeTone.neutral,
                    compact: true,
                  ),
                  OrtakStatusBadge(
                    icon: Icons.qr_code_rounded,
                    label: AppStrings.joinByCode,
                    tone: OrtakBadgeTone.neutral,
                    compact: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      1 => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: AppRadii.sheetBorder,
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  size: 44,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: const [
                  OrtakStatusBadge(
                    icon: Icons.balance_rounded,
                    label: AppStrings.splitEqual,
                    tone: OrtakBadgeTone.neutral,
                    compact: true,
                  ),
                  OrtakStatusBadge(
                    icon: Icons.edit_note_rounded,
                    label: AppStrings.splitCustom,
                    tone: OrtakBadgeTone.neutral,
                    compact: true,
                  ),
                  OrtakStatusBadge(
                    icon: Icons.percent_rounded,
                    label: AppStrings.splitPercent,
                    tone: OrtakBadgeTone.neutral,
                    compact: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      _ => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: appColors.positive.withValues(alpha: 0.12),
                  borderRadius: AppRadii.sheetBorder,
                ),
                child: Icon(
                  Icons.account_balance_rounded,
                  size: 44,
                  color: appColors.positive,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  OrtakStatusBadge.settled(compact: true),
                  OrtakStatusBadge.receivable(compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    };
  }
}
