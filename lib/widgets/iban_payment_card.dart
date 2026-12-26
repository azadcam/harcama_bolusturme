import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../models/user_profile.dart';
import '../services/debt_simplifier.dart';
import '../services/iban_helper.dart';
import '../theme/app_theme.dart';

/// 4'lü bloklar hâlinde biçimlendirilmiş IBAN, banka ve hesap sahibi bilgisi,
/// tek dokunuşla kopyalama (dokunsal geri bildirim + görsel onay) ve alıcı adı
/// eşleşme uyarısı içeren ödeme kartı.
class IbanPaymentCard extends StatefulWidget {
  const IbanPaymentCard({
    super.key,
    required this.creditorProfile,
    required this.amountKurus,
    required this.amountEnabled,
  });

  final UserProfile? creditorProfile;
  final int amountKurus;
  final bool amountEnabled;

  @override
  State<IbanPaymentCard> createState() => _IbanPaymentCardState();
}

class _IbanPaymentCardState extends State<IbanPaymentCard> {
  bool _ibanCopied = false;
  bool _amountCopied = false;
  Timer? _ibanTimer;
  Timer? _amountTimer;

  @override
  void dispose() {
    _ibanTimer?.cancel();
    _amountTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyIban(String rawIban) async {
    await Clipboard.setData(ClipboardData(text: rawIban));
    unawaited(HapticFeedback.lightImpact());
    if (!mounted) return;
    _ibanTimer?.cancel();
    setState(() => _ibanCopied = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('IBAN kopyalandı.')));
    _ibanTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _ibanCopied = false);
      }
    });
  }

  Future<void> _copyAmount() async {
    final text = DebtSimplifier.fromKurus(widget.amountKurus)
        .toStringAsFixed(2)
        .replaceAll('.', ',');
    await Clipboard.setData(ClipboardData(text: text));
    unawaited(HapticFeedback.lightImpact());
    if (!mounted) return;
    _amountTimer?.cancel();
    setState(() => _amountCopied = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Tutar kopyalandı.')));
    _amountTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _amountCopied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final profile = widget.creditorProfile;
    final hasIban = profile?.hasIban ?? false;
    final formattedIban = hasIban ? IbanHelper.format(profile!.iban!) : null;
    final holderName = profile == null
        ? ''
        : (profile.ibanHolderName?.trim().isNotEmpty == true
              ? profile.ibanHolderName!.trim()
              : profile.fullName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: hasIban
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.account_balance_rounded,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              profile!.bankName?.trim().isNotEmpty == true
                                  ? profile.bankName!.trim()
                                  : 'Banka Bilgisi',
                              style: AppTypography.sectionTitle(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        holderName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm + 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
                          borderRadius: AppRadii.buttonBorder,
                        ),
                        child: Semantics(
                          label: 'IBAN: $formattedIban',
                          child: SelectableText(
                            formattedIban!,
                            style: AppTypography.tabular(
                              theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: AppSpacing.sm + 2),
                      const Expanded(
                        child: Text(
                          'Alacaklı henüz profilinde IBAN tanımlamamış. '
                          'Ödemeyi elden veya başka bir yöntemle yaptıysanız '
                          'aşağıdan onaya gönderebilirsiniz.',
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            if (hasIban) ...[
              Expanded(
                child: Semantics(
                  button: true,
                  label: _ibanCopied ? AppStrings.copied : AppStrings.copyIban,
                  child: OutlinedButton.icon(
                    onPressed: () => _copyIban(profile!.iban!),
                    icon: Icon(
                      _ibanCopied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 18,
                      color: _ibanCopied ? appColors.positive : null,
                    ),
                    label: Text(
                      _ibanCopied ? AppStrings.copied : AppStrings.copyIban,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: Semantics(
                button: true,
                label: _amountCopied
                    ? AppStrings.copied
                    : AppStrings.copyAmount,
                child: OutlinedButton.icon(
                  onPressed: widget.amountEnabled ? _copyAmount : null,
                  icon: Icon(
                    _amountCopied
                        ? Icons.check_rounded
                        : Icons.payments_outlined,
                    size: 18,
                    color: _amountCopied ? appColors.positive : null,
                  ),
                  label: Text(
                    _amountCopied ? AppStrings.copied : AppStrings.copyAmount,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (hasIban) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            container: true,
            label: AppStrings.ibanNameMatchWarning,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: appColors.pending.withValues(alpha: 0.10),
                borderRadius: AppRadii.buttonBorder,
                border: Border.all(
                  color: appColors.pending.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: appColors.pending,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      AppStrings.ibanNameMatchWarning,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
