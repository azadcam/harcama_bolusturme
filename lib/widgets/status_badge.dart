import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../models/payment_method.dart';
import '../theme/app_theme.dart';

enum OrtakBadgeTone { positive, negative, neutral, pending }

/// Renk + açıklayıcı ikon + kısa Türkçe metin etiketini birlikte sunan
/// erişilebilir durum rozeti. Renk hiçbir zaman tek başına anlam taşımaz.
class OrtakStatusBadge extends StatelessWidget {
  const OrtakStatusBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.tone,
    this.semanticLabel,
    this.compact = false,
  });

  factory OrtakStatusBadge.receivable({
    Key? key,
    String label = AppStrings.receivableStatus,
    String? semanticLabel,
    bool compact = false,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.arrow_downward_rounded,
    label: label,
    tone: OrtakBadgeTone.positive,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.debt({
    Key? key,
    String label = AppStrings.debtorStatus,
    String? semanticLabel,
    bool compact = false,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.arrow_upward_rounded,
    label: label,
    tone: OrtakBadgeTone.negative,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.settled({
    Key? key,
    String label = AppStrings.settledStatus,
    String? semanticLabel,
    bool compact = false,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.check_circle_outline_rounded,
    label: label,
    tone: OrtakBadgeTone.neutral,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.pending({
    Key? key,
    String label = AppStrings.pendingApprovalStatus,
    String? semanticLabel,
    bool compact = false,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.hourglass_top_rounded,
    label: label,
    tone: OrtakBadgeTone.pending,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.partial({
    Key? key,
    String label = AppStrings.partialPaymentStatus,
    String? semanticLabel,
    bool compact = false,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.pie_chart_outline_rounded,
    label: label,
    tone: OrtakBadgeTone.pending,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.edited({
    Key? key,
    String label = AppStrings.editedLabel,
    String? semanticLabel,
    bool compact = true,
  }) => OrtakStatusBadge(
    key: key,
    icon: Icons.edit_outlined,
    label: label,
    tone: OrtakBadgeTone.neutral,
    semanticLabel: semanticLabel ?? 'Durum: $label',
    compact: compact,
  );

  factory OrtakStatusBadge.paymentMethod(
    PaymentMethod method, {
    Key? key,
    bool compact = true,
  }) {
    final (icon, label, tone) = switch (method) {
      PaymentMethod.cash => (
        Icons.payments_outlined,
        AppStrings.paymentMethodCash,
        OrtakBadgeTone.positive,
      ),
      PaymentMethod.transfer => (
        Icons.account_balance_outlined,
        AppStrings.paymentMethodTransfer,
        OrtakBadgeTone.neutral,
      ),
      PaymentMethod.other => (
        Icons.receipt_outlined,
        AppStrings.paymentMethodOther,
        OrtakBadgeTone.pending,
      ),
    };
    return OrtakStatusBadge(
      key: key,
      icon: icon,
      label: label,
      tone: tone,
      semanticLabel: '${AppStrings.paymentMethodLabel}: $label',
      compact: compact,
    );
  }

  final IconData icon;
  final String label;
  final OrtakBadgeTone tone;
  final String? semanticLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final appColors = context.appColors;
    final color = switch (tone) {
      OrtakBadgeTone.positive => appColors.positive,
      OrtakBadgeTone.negative => appColors.negative,
      OrtakBadgeTone.pending => appColors.pending,
      OrtakBadgeTone.neutral => appColors.neutral,
    };

    return Semantics(
      container: true,
      label: semanticLabel ?? label,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.sm : AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: AppRadii.pillBorder,
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 13 : 15, color: color),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
