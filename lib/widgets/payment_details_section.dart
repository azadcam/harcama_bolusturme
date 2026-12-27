import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/payment_method.dart';
import '../theme/app_theme.dart';
import 'receipt_image_viewer.dart';
import 'status_badge.dart';

/// Ödeme yöntemi rozeti (renk + ikon + metin), opsiyonel not ve imzalı URL
/// ile açılan "Dekontu gör" aksiyonunu gösteren ortak bileşen.
class PaymentDetailsSection extends StatelessWidget {
  const PaymentDetailsSection({
    super.key,
    required this.paymentMethod,
    required this.repository,
    this.paymentNote,
    this.paymentReceiptPath,
    this.compact = false,
  });

  final PaymentMethod paymentMethod;
  final OrtakRepository repository;
  final String? paymentNote;
  final String? paymentReceiptPath;
  final bool compact;

  bool get _hasNote => paymentNote != null && paymentNote!.trim().isNotEmpty;
  bool get _hasReceipt =>
      paymentReceiptPath != null && paymentReceiptPath!.trim().isNotEmpty;

  Future<void> _openReceipt(BuildContext context) async {
    final path = paymentReceiptPath;
    if (path == null || path.trim().isEmpty) return;
    final resolved = await repository.resolvePaymentReceiptUrl(path);
    if (!context.mounted) return;
    if (resolved == null || resolved.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.paymentReceiptUnavailable)),
      );
      return;
    }
    await ReceiptImageViewer.show(
      context,
      imagePath: resolved,
      title: AppStrings.paymentReceiptTitle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OrtakStatusBadge.paymentMethod(paymentMethod, compact: compact),
            if (_hasReceipt)
              TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                ),
                onPressed: () => _openReceipt(context),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text(AppStrings.viewPaymentReceipt),
              ),
          ],
        ),
        if (_hasNote) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            paymentNote!.trim(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
