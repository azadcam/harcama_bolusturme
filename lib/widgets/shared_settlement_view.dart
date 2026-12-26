import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/ortak_repository.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/iban_helper.dart';
import '../theme/app_theme.dart';

class SharedSettlementView extends StatefulWidget {
  const SharedSettlementView({
    super.key,
    required this.data,
    required this.repository,
    required this.onChanged,
  });

  final SharedGroupDetailData data;
  final OrtakRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<SharedSettlementView> createState() => _SharedSettlementViewState();
}

class _SharedSettlementViewState extends State<SharedSettlementView> {
  final Set<String> _processingIds = {};

  Future<void> _openPaySheet(
    BuildContext context,
    DebtTransfer transfer,
  ) async {
    final creditorProfile = transfer.toMember.userId == null
        ? null
        : widget.data.memberProfiles[transfer.toMember.userId!];

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _IbanPaymentSheet(
        transfer: transfer,
        creditorProfile: creditorProfile,
        onMarkPaid: (amount) async {
          try {
            await widget.repository.createSettlementRequest(
              groupId: widget.data.group.id,
              fromMemberId: transfer.fromMember.id,
              toMemberId: transfer.toMember.id,
              amount: amount,
            );
            if (sheetContext.mounted) {
              Navigator.of(sheetContext).pop();
            }
            await widget.onChanged();
            if (context.mounted) {
              final isPartial =
                  DebtSimplifier.toKurus(amount) <
                  DebtSimplifier.toKurus(transfer.amount);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isPartial
                        ? 'Kısmi ödeme bildirimi alacaklının onayına gönderildi.'
                        : 'Ödeme bildirimi alacaklının onayına gönderildi.',
                  ),
                ),
              );
            }
          } on OrtakException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(e.message),
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
              );
            }
          }
        },
      ),
    );
  }

  Future<void> _sendReminder(
    BuildContext context,
    DebtTransfer transfer,
  ) async {
    final myProfile = transfer.toMember.userId == null
        ? null
        : widget.data.memberProfiles[transfer.toMember.userId!];
    final ibanLine = myProfile != null && myProfile.hasIban
        ? '\nIBAN: ${IbanHelper.format(myProfile.iban!)}'
              '${myProfile.bankName == null ? '' : '\nBanka: ${myProfile.bankName}'}'
              '${myProfile.ibanHolderName == null ? '' : '\nAlıcı: ${myProfile.ibanHolderName}'}'
        : '';

    await SharePlus.instance.share(
      ShareParams(
        text:
            'Merhaba ${transfer.fromMember.displayName}, "${widget.data.group.name}" '
            'grubunda ${formatCurrency(transfer.amount)} tutarında bakiyen '
            'bulunuyor. Müsait olduğunda gönderebilir misin?$ibanLine',
      ),
    );
  }

  Future<void> _approveRequest(
    BuildContext context,
    SettlementRequestInfo request,
  ) async {
    if (_processingIds.contains(request.id)) return;
    setState(() => _processingIds.add(request.id));
    try {
      await widget.repository.approveSettlementRequest(request.id);
      await widget.onChanged();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ödeme onaylandı ve borç güncellendi.')),
      );
    } on OrtakException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(request.id));
      }
    }
  }

  Future<void> _rejectRequest(
    BuildContext context,
    SettlementRequestInfo request,
  ) async {
    if (_processingIds.contains(request.id)) return;
    setState(() => _processingIds.add(request.id));
    try {
      await widget.repository.rejectSettlementRequest(request.id);
      await widget.onChanged();
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Ödeme talebi reddedildi.')));
    } on OrtakException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(request.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final theme = Theme.of(context);
    final summary = DebtSimplifier.simplify(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    final uid = widget.repository.currentUserId;
    final memberMap = {for (final m in data.members) m.id: m};
    final pendingRequests = data.settlementRequests
        .where((r) => r.isPending)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        if (pendingRequests.isNotEmpty) ...[
          Text(
            'Bekleyen Ödeme Onayları (${pendingRequests.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...pendingRequests.map((req) {
            final from = memberMap[req.fromMemberId];
            final to = memberMap[req.toMemberId];
            final amCreditor =
                uid != null && to?.userId == uid && from?.userId != uid;
            final isBusy = _processingIds.contains(req.id);
            final fromBal =
                summary.netBalancesKurusByMemberId[req.fromMemberId] ?? 0;
            final toBal =
                summary.netBalancesKurusByMemberId[req.toMemberId] ?? 0;
            final openDebtKurus = [
              fromBal < 0 ? -fromBal : 0,
              toBal > 0 ? toBal : 0,
            ].reduce((a, b) => a < b ? a : b);
            final reqKurus = DebtSimplifier.toKurus(req.amount);
            final isPartial = openDebtKurus > 0 && reqKurus < openDebtKurus;
            final remainingAfterKurus = openDebtKurus - reqKurus;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${from?.displayName ?? 'Üye'} → ${to?.displayName ?? 'Üye'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            formatCurrency(req.amount),
                            style: AppTheme.tabularStyle(
                              TextStyle(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (isPartial) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Kısmi Ödeme',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            Text(
                              'Kalan borç: ${formatCurrency(DebtSimplifier.fromKurus(remainingAfterKurus))}',
                              style: AppTheme.tabularStyle(
                                theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (amCreditor)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _rejectRequest(context, req),
                              child: const Text('Reddet'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _approveRequest(context, req),
                              child: const Text('Onayla'),
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Icon(
                              Icons.hourglass_top_rounded,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Onay Bekliyor',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
        ],
        Text(
          'Net Bakiyeler',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < data.members.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Builder(
                  builder: (context) {
                    final m = data.members[i];
                    final balKurus =
                        summary.netBalancesKurusByMemberId[m.id] ?? 0;
                    final bal = DebtSimplifier.fromKurus(balKurus);
                    final color = balKurus > 0
                        ? AppTheme.positiveFor(context)
                        : balKurus < 0
                        ? AppTheme.negativeFor(context)
                        : theme.colorScheme.onSurfaceVariant;
                    return ListTile(
                      title: Text(
                        m.hasLeft
                            ? '${m.displayName} (Ayrıldı)'
                            : m.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        balKurus > 0
                            ? 'Alacaklı'
                            : balKurus < 0
                            ? 'Borçlu'
                            : 'Dengede',
                        style: TextStyle(color: color),
                      ),
                      trailing: Text(
                        '${balKurus > 0 ? '+' : ''}${formatCurrency(bal)}',
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            color: color,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Önerilen Transferler',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (summary.transfers.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 44,
                    color: AppTheme.positiveFor(context),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tüm hesaplar dengede!',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          )
        else
          ...summary.transfers.map((transfer) {
            final amDebtor =
                transfer.fromMember.userId != null &&
                transfer.fromMember.userId == uid;
            final amCreditor =
                transfer.toMember.userId != null &&
                transfer.toMember.userId == uid;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${transfer.fromMember.displayName} → ${transfer.toMember.displayName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatCurrency(transfer.amount),
                              style: AppTheme.tabularStyle(
                                TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (amDebtor)
                        FilledButton(
                          onPressed: () => _openPaySheet(context, transfer),
                          child: const Text('Öde'),
                        )
                      else if (amCreditor)
                        OutlinedButton.icon(
                          onPressed: () => _sendReminder(context, transfer),
                          icon: const Icon(Icons.share_outlined, size: 16),
                          label: const Text('Hatırlat'),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _IbanPaymentSheet extends StatefulWidget {
  const _IbanPaymentSheet({
    required this.transfer,
    required this.creditorProfile,
    required this.onMarkPaid,
  });

  final DebtTransfer transfer;
  final UserProfile? creditorProfile;
  final Future<void> Function(double amount) onMarkPaid;

  @override
  State<_IbanPaymentSheet> createState() => _IbanPaymentSheetState();
}

class _IbanPaymentSheetState extends State<_IbanPaymentSheet> {
  late final TextEditingController _amountController;
  bool _isSubmitting = false;

  int get _totalDebtKurus => DebtSimplifier.toKurus(widget.transfer.amount);

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.transfer.amount.toStringAsFixed(2).replaceAll('.', ','),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? get _enteredKurus {
    final parsed = parseAmount(_amountController.text);
    if (parsed == null) return null;
    return DebtSimplifier.toKurus(parsed);
  }

  String? get _validationError {
    final kurus = _enteredKurus;
    if (kurus == null || kurus <= 0) {
      return 'Ödeme tutarı 0,00 ₺ değerinden büyük olmalıdır.';
    }
    if (kurus > _totalDebtKurus) {
      return 'Ödeme tutarı kalan borçtan '
          '(${formatCurrency(DebtSimplifier.fromKurus(_totalDebtKurus))}) büyük olamaz.';
    }
    return null;
  }

  Future<void> _submit() async {
    final kurus = _enteredKurus;
    if (kurus == null || _validationError != null || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.onMarkPaid(DebtSimplifier.fromKurus(kurus));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final creditorProfile = widget.creditorProfile;
    final hasIban = creditorProfile?.hasIban ?? false;
    final formattedIban = hasIban
        ? IbanHelper.format(creditorProfile!.iban!)
        : null;
    final errorText = _validationError;
    final enteredKurus = _enteredKurus ?? 0;
    final validPayKurus = errorText == null ? enteredKurus : 0;
    final remainingKurus = errorText == null
        ? _totalDebtKurus - enteredKurus
        : _totalDebtKurus;
    final isPartial = errorText == null && enteredKurus < _totalDebtKurus;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ödeme Bilgileri',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.transfer.toMember.displayName} kişisine toplam borç: '
              '${formatCurrency(widget.transfer.amount)}',
              style: AppTheme.tabularStyle(
                theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: AppTheme.tabularStyle(
                theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              decoration: InputDecoration(
                labelText: 'Ödenecek Tutar (₺)',
                errorText: errorText,
                suffixText: isPartial ? 'Kısmi Ödeme' : 'Tam Ödeme',
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ödenecek', style: theme.textTheme.bodySmall),
                      Text(
                        formatCurrency(DebtSimplifier.fromKurus(validPayKurus)),
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Kalan Borç', style: theme.textTheme.bodySmall),
                      Text(
                        formatCurrency(
                          DebtSimplifier.fromKurus(remainingKurus),
                        ),
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            color: remainingKurus > 0
                                ? AppTheme.negativeFor(context)
                                : AppTheme.positiveFor(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: hasIban
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            creditorProfile?.ibanHolderName ??
                                creditorProfile!.fullName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          if (creditorProfile?.bankName != null) ...[
                            const SizedBox(height: 2),
                            Text(creditorProfile!.bankName!),
                          ],
                          const SizedBox(height: 8),
                          SelectableText(
                            formattedIban!,
                            style: AppTheme.tabularStyle(
                              const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                letterSpacing: 0.5,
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
                          const SizedBox(width: 10),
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
            const SizedBox(height: 12),
            Row(
              children: [
                if (hasIban) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: creditorProfile!.iban!),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('IBAN kopyalandı.')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text("IBAN'ı Kopyala"),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: errorText != null
                        ? null
                        : () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: DebtSimplifier.fromKurus(validPayKurus)
                                    .toStringAsFixed(2)
                                    .replaceAll('.', ','),
                              ),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Tutar kopyalandı.'),
                              ),
                            );
                          },
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Tutarı Kopyala'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: (errorText != null || _isSubmitting) ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                isPartial
                    ? 'Kısmi Ödemeyi Onaya Gönder'
                    : 'Ödemeyi Yaptım (Onaya Gönder)',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
