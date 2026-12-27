import 'package:material_ui/material_ui.dart';

/// 4 / 8 px tabanlı boşluk ölçeği.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

/// Kart, buton, chip ve dialog için merkezi köşe yarıçapı token'ları.
abstract final class AppRadii {
  static const double sm = 8;
  static const double chip = 10;
  static const double button = 12;
  static const double card = 16;
  static const double sheet = 20;
  static const double dialog = 24;
  static const double pill = 999;

  static final BorderRadius smBorder = BorderRadius.circular(sm);
  static final BorderRadius chipBorder = BorderRadius.circular(chip);
  static final BorderRadius buttonBorder = BorderRadius.circular(button);
  static final BorderRadius cardBorder = BorderRadius.circular(card);
  static final BorderRadius sheetBorder = BorderRadius.circular(sheet);
  static final BorderRadius dialogBorder = BorderRadius.circular(dialog);
  static final BorderRadius pillBorder = BorderRadius.circular(pill);
}

/// Başlık, gövde ve tutarlar için merkezi tipografi yardımcıları.
/// Tüm parasal stiller `FontFeature.tabularFigures()` içerir.
abstract final class AppTypography {
  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(fontFeatures: tabularFeatures);
  }

  static TextStyle amountLarge(BuildContext context, {Color? color}) {
    return tabular(
      Theme.of(context).textTheme.headlineMedium
          ?.copyWith(fontWeight: FontWeight.bold, color: color),
    );
  }

  static TextStyle amountMedium(BuildContext context, {Color? color}) {
    return tabular(
      Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold, color: color),
    );
  }

  static TextStyle amountSmall(BuildContext context, {Color? color}) {
    return tabular(
      Theme.of(context).textTheme.bodyMedium
          ?.copyWith(fontWeight: FontWeight.w700, color: color),
    );
  }

  static TextStyle sectionTitle(BuildContext context) {
    return (Theme.of(context).textTheme.titleSmall ?? const TextStyle())
        .copyWith(fontWeight: FontWeight.bold);
  }

  static TextStyle cardTitle(BuildContext context) {
    return (Theme.of(context).textTheme.titleMedium ?? const TextStyle())
        .copyWith(fontWeight: FontWeight.bold);
  }

  static TextStyle mutedCaption(BuildContext context) {
    return (Theme.of(context).textTheme.bodySmall ?? const TextStyle())
        .copyWith(color: context.appColors.mutedText);
  }
}

/// Aydınlık ve karanlık modla tam uyumlu anlamsal renk token'ları.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.positive,
    required this.negative,
    required this.neutral,
    required this.pending,
    required this.warningSurface,
    required this.warningForeground,
    required this.warningBorder,
    required this.surfaceCard,
    required this.subtleBorder,
    required this.mutedText,
    required this.onAccent,
    required this.qrBackground,
    required this.viewerBackground,
    required this.viewerForeground,
    required this.viewerMuted,
    required this.chartPalette,
    required this.avatarPalette,
  });

  final Color positive;
  final Color negative;
  final Color neutral;
  final Color pending;
  final Color warningSurface;
  final Color warningForeground;
  final Color warningBorder;
  final Color surfaceCard;
  final Color subtleBorder;
  final Color mutedText;
  final Color onAccent;
  final Color qrBackground;
  final Color viewerBackground;
  final Color viewerForeground;
  final Color viewerMuted;
  final List<Color> chartPalette;
  final List<Color> avatarPalette;

  static const AppColors light = AppColors(
    positive: Color(0xFF15803D),
    negative: Color(0xFFDC2626),
    neutral: Color(0xFF475569),
    pending: Color(0xFFB45309),
    warningSurface: Color(0xFFFEF3C7),
    warningForeground: Color(0xFF92400E),
    warningBorder: Color(0xFFD97706),
    surfaceCard: Color(0xFFFFFFFF),
    subtleBorder: Color(0xFFE5E7EB),
    mutedText: Color(0xFF4B5563),
    onAccent: Color(0xFFFFFFFF),
    qrBackground: Color(0xFFFFFFFF),
    viewerBackground: Color(0xFF000000),
    viewerForeground: Color(0xFFFFFFFF),
    viewerMuted: Color(0xB3FFFFFF),
    chartPalette: [
      Color(0xFF0F766E),
      Color(0xFF1D4ED8),
      Color(0xFFD97706),
      Color(0xFFDC2626),
      Color(0xFF7C3AED),
      Color(0xFF15803D),
    ],
    avatarPalette: [
      Color(0xFF0F766E),
      Color(0xFF1D4ED8),
      Color(0xFFD97706),
      Color(0xFF7C3AED),
      Color(0xFFBE123C),
    ],
  );

  static const AppColors dark = AppColors(
    positive: Color(0xFF4ADE80),
    negative: Color(0xFFF87171),
    neutral: Color(0xFF94A3B8),
    pending: Color(0xFFFB923C),
    warningSurface: Color(0xFF3F2305),
    warningForeground: Color(0xFFFDE68A),
    warningBorder: Color(0xFF92400E),
    surfaceCard: Color(0xFF182026),
    subtleBorder: Color(0xFF26323B),
    mutedText: Color(0xFF9CA3AF),
    onAccent: Color(0xFFFFFFFF),
    qrBackground: Color(0xFFFFFFFF),
    viewerBackground: Color(0xFF000000),
    viewerForeground: Color(0xFFFFFFFF),
    viewerMuted: Color(0xB3FFFFFF),
    chartPalette: [
      Color(0xFF2DD4BF),
      Color(0xFF60A5FA),
      Color(0xFFFB923C),
      Color(0xFFF87171),
      Color(0xFFA78BFA),
      Color(0xFF4ADE80),
    ],
    avatarPalette: [
      Color(0xFF0F766E),
      Color(0xFF1D4ED8),
      Color(0xFFB45309),
      Color(0xFF6D28D9),
      Color(0xFFBE123C),
    ],
  );

  @override
  AppColors copyWith({
    Color? positive,
    Color? negative,
    Color? neutral,
    Color? pending,
    Color? warningSurface,
    Color? warningForeground,
    Color? warningBorder,
    Color? surfaceCard,
    Color? subtleBorder,
    Color? mutedText,
    Color? onAccent,
    Color? qrBackground,
    Color? viewerBackground,
    Color? viewerForeground,
    Color? viewerMuted,
    List<Color>? chartPalette,
    List<Color>? avatarPalette,
  }) {
    return AppColors(
      positive: positive ?? this.positive,
      negative: negative ?? this.negative,
      neutral: neutral ?? this.neutral,
      pending: pending ?? this.pending,
      warningSurface: warningSurface ?? this.warningSurface,
      warningForeground: warningForeground ?? this.warningForeground,
      warningBorder: warningBorder ?? this.warningBorder,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      mutedText: mutedText ?? this.mutedText,
      onAccent: onAccent ?? this.onAccent,
      qrBackground: qrBackground ?? this.qrBackground,
      viewerBackground: viewerBackground ?? this.viewerBackground,
      viewerForeground: viewerForeground ?? this.viewerForeground,
      viewerMuted: viewerMuted ?? this.viewerMuted,
      chartPalette: chartPalette ?? this.chartPalette,
      avatarPalette: avatarPalette ?? this.avatarPalette,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      positive: Color.lerp(positive, other.positive, t) ?? positive,
      negative: Color.lerp(negative, other.negative, t) ?? negative,
      neutral: Color.lerp(neutral, other.neutral, t) ?? neutral,
      pending: Color.lerp(pending, other.pending, t) ?? pending,
      warningSurface:
          Color.lerp(warningSurface, other.warningSurface, t) ?? warningSurface,
      warningForeground:
          Color.lerp(warningForeground, other.warningForeground, t) ??
          warningForeground,
      warningBorder:
          Color.lerp(warningBorder, other.warningBorder, t) ?? warningBorder,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t) ?? surfaceCard,
      subtleBorder:
          Color.lerp(subtleBorder, other.subtleBorder, t) ?? subtleBorder,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      qrBackground:
          Color.lerp(qrBackground, other.qrBackground, t) ?? qrBackground,
      viewerBackground:
          Color.lerp(viewerBackground, other.viewerBackground, t) ??
          viewerBackground,
      viewerForeground:
          Color.lerp(viewerForeground, other.viewerForeground, t) ??
          viewerForeground,
      viewerMuted: Color.lerp(viewerMuted, other.viewerMuted, t) ?? viewerMuted,
      chartPalette: t < 0.5 ? chartPalette : other.chartPalette,
      avatarPalette: t < 0.5 ? avatarPalette : other.avatarPalette,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppColors.dark
          : AppColors.light);
}
