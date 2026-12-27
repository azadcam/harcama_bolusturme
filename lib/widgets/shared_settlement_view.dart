import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/payment_method.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../screens/member_statement_screen.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/iban_helper.dart';
import '../services/member_display_helper.dart';
import '../theme/app_theme.dart';
import 'fintech_widgets.dart';
import 'iban_payment_card.dart';
import 'payment_details_section.dart';
import 'status_badge.dart';

typedef PaymentReceiptPicker = Future<String?> Function();

class _PaymentDetailsInput {
  const _PaymentDetailsInput({
    required this.amount,
    required this.paymentMethod,
    this.paymentNote,
    this.localReceiptPath,
  });

  final double amount;
  final PaymentMethod paymentMethod;
  final String? paymentNote;
  final String? localReceiptPath;
}

class SharedSettlementView extends StatefulWidget {
  const SharedSettlementView({
    super.key,
    required this.data,
    required this.repository,
    required this.onChanged,
    this.onPickReceipt,
  });

  final SharedGroupDetailData data;
  final OrtakRepository repository;
  final Future<void> Function() onChanged;
  final PaymentReceiptPicker? onPickReceipt;

  @override
  State<SharedSettlementView> createState() => _SharedSettlementViewState();
}

class _SharedSettlementViewState extends State<SharedSettlementView> {
  final Set<String> _processingIds = {};

  Future<String?> _pickReceiptImage(BuildContext context) async {
    final customPicker = widget.onPickReceipt;
    if (customPicker != null) {
      return customPicker();
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.pickFromCamera),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(AppStrings.pickFromGallery),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
    );
    return picked?.path;
  }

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
        onPickReceipt: () => _pickReceiptImage(sheetContext),
        onMarkPaid: (input) async {
          try {
            String? uploadedReceiptPath;
            if (input.localReceiptPath != null &&
                input.localReceiptPath!.trim().isNotEmpty) {
              uploadedReceiptPath = await widget.repository
                  .uploadPaymentReceiptImage(
                    groupId: widget.data.group.id,
                    localFilePath: input.localReceiptPath!,
                  );
            }
            await widget.repository.createSettlementRequest(
              groupId: widget.data.group.id,
              fromMemberId: transfer.fromMember.id,
              toMemberId: transfer.toMember.id,
              amount: input.amount,
              paymentMethod: input.paymentMethod,
              paymentNote: input.paymentNote,
              paymentReceiptPath: uploadedReceiptPath,
            );
            if (sheetContext.mounted) {
              Navigator.of(sheetContext).pop();
            }
            await widget.onChanged();
            if (context.mounted) {
              final isPartial =
                  DebtSimplifier.toKurus(input.amount) <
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

  Future<void> _openGuestSettlementSheet(
    BuildContext context,
    DebtTransfer transfer,
    Map<String, String> memberLabels,
  ) async {
    final fromLabel =
        memberLabels[transfer.fromMember.id] ?? transfer.fromMember.displayName;
    final toLabel =
        memberLabels[transfer.toMember.id] ?? transfer.toMember.displayName;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _GuestSettlementSheet(
        transfer: transfer,
        fromLabel: fromLabel,
        toLabel: toLabel,
        onPickReceipt: () => _pickReceiptImage(sheetContext),
        onRecord: (input) async {
          try {
            String? uploadedReceiptPath;
            if (input.localReceiptPath != null &&
                input.localReceiptPath!.trim().isNotEmpty) {
              uploadedReceiptPath = await widget.repository
                  .uploadPaymentReceiptImage(
                    groupId: widget.data.group.id,
                    localFilePath: input.localReceiptPath!,
                  );
            }
            await widget.repository.recordGuestSettlement(
              groupId: widget.data.group.id,
              fromMemberId: transfer.fromMember.id,
              toMemberId: transfer.toMember.id,
              amount: input.amount,
              paymentMethod: input.paymentMethod,
              paymentNote: input.paymentNote,
              paymentReceiptPath: uploadedReceiptPath,
            );
            if (sheetContext.mounted) {
              Navigator.of(sheetContext).pop();
            }
            await widget.onChanged();
            if (context.mounted) {
              final isPartial =
                  DebtSimplifier.toKurus(input.amount) <
                  DebtSimplifier.toKurus(transfer.amount);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isPartial
                        ? AppStrings.guestPartialPaymentRecorded
                        : AppStrings.guestPaymentRecorded,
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

  void _openMemberStatement(BuildContext context, SharedGroupMember member) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MemberStatementScreen(
          data: widget.data,
          member: member,
          currentUserId: widget.repository.currentUserId,
        ),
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

  Future<void> _confirmCancelSettlement(
    BuildContext context,
    SharedExpense settlement,
  ) async {
    if (_processingIds.contains(settlement.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.cancelSettlementConfirmTitle),
        content: const Text(AppStrings.cancelSettlementConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.cancelSettlement),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _processingIds.add(settlement.id));
    try {
      await widget.repository.cancelSettlement(
        groupId: widget.data.group.id,
        expenseId: settlement.id,
      );
      await widget.onChanged();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.settlementCancelled)),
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
        setState(() => _processingIds.remove(settlement.id));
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
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: uid,
      profiles: data.memberProfiles,
    );
    final memberLabelsWithLeft = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: uid,
      profiles: data.memberProfiles,
      includeLeftTag: true,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: data.members,
      paletteLength: context.appColors.avatarPalette.length,
    );
    final pendingRequests = data.settlementRequests
        .where((r) => r.isPending)
        .toList();
    final completedSettlements =
        data.expenses.where((e) => e.isSettlement && !e.isDeleted).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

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
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${memberLabels[req.fromMemberId] ?? 'Üye'} → ${memberLabels[req.toMemberId] ?? 'Üye'}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            formatCurrency(req.amount),
                            style: AppTypography.amountSmall(
                              context,
                              color: AppTheme.neutralFor(context),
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
                            OrtakStatusBadge.partial(compact: true),
                            Text(
                              '${AppStrings.remainingDebtLabel}: '
                              '${formatCurrency(DebtSimplifier.fromKurus(remainingAfterKurus))}',
                              style: AppTypography.mutedCaption(context),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 6),
                      PaymentDetailsSection(
                        paymentMethod: req.paymentMethod,
                        paymentNote: req.paymentNote,
                        paymentReceiptPath: req.paymentReceiptPath,
                        repository: widget.repository,
                        compact: true,
                      ),
                      const SizedBox(height: 8),
                      if (amCreditor)
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            TextButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _rejectRequest(context, req),
                              child: const Text(AppStrings.reject),
                            ),
                            FilledButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _approveRequest(context, req),
                              child: const Text(AppStrings.approve),
                            ),
                          ],
                        )
                      else
                        OrtakStatusBadge.pending(compact: true),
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
                    final color = AppTheme.balanceColorFor(context, balKurus);
                    final badge = balKurus > 0
                        ? OrtakStatusBadge.receivable(compact: true)
                        : balKurus < 0
                        ? OrtakStatusBadge.debt(compact: true)
                        : OrtakStatusBadge.settled(compact: true);
                    final memberTitle =
                        memberLabelsWithLeft[m.id] ?? m.displayName;
                    final amountText =
                        '${balKurus > 0 ? '+' : ''}${formatCurrency(bal)}';
                    return Semantics(
                      container: true,
                      button: true,
                      label:
                          '$memberTitle, $amountText, ${AppStrings.whyThisAmount}',
                      child: InkWell(
                        borderRadius: AppRadii.cardBorder,
                        onTap: () => _openMemberStatement(context, m),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                MemberAvatar(
                                  key: ValueKey('settlement-avatar-${m.id}'),
                                  name: m.displayName,
                                  colorIndex: colorIndices[m.id] ?? 0,
                                  radius: 16,
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: AppSpacing.sm,
                                        runSpacing: AppSpacing.xs,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            memberTitle,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            amountText,
                                            style: AppTypography.amountSmall(
                                              context,
                                              color: color,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      badge,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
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
                    color: AppTheme.neutralFor(context),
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
            final canRecordGuest = data.canRecordGuestSettlement(
              fromMember: transfer.fromMember,
              toMember: transfer.toMember,
              userId: uid,
            );
            final statementTarget = amCreditor
                ? transfer.toMember
                : transfer.fromMember;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${memberLabels[transfer.fromMember.id] ?? transfer.fromMember.displayName} → ${memberLabels[transfer.toMember.id] ?? transfer.toMember.displayName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatCurrency(transfer.amount),
                                style: AppTypography.amountSmall(
                                  context,
                                  color: AppTheme.neutralFor(context),
                                ),
                              ),
                            ],
                          ),
                          if (amDebtor)
                            Semantics(
                              button: true,
                              label:
                                  '${transfer.toMember.displayName} kişisine ${formatCurrency(transfer.amount)} öde',
                              child: FilledButton(
                                onPressed: () =>
                                    _openPaySheet(context, transfer),
                                child: const Text(AppStrings.pay),
                              ),
                            )
                          else if (canRecordGuest)
                            Semantics(
                              button: true,
                              label:
                                  '${transfer.fromMember.displayName} misafir ödemesini kaydet',
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () => _openGuestSettlementSheet(
                                  context,
                                  transfer,
                                  memberLabels,
                                ),
                                child: const Text(AppStrings.recordPayment),
                              ),
                            )
                          else if (amCreditor)
                            Semantics(
                              button: true,
                              label:
                                  '${transfer.fromMember.displayName} kişisine hatırlat',
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    _sendReminder(context, transfer),
                                icon: const Icon(
                                  Icons.share_outlined,
                                  size: 16,
                                ),
                                label: const Text(AppStrings.remind),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () =>
                            _openMemberStatement(context, statementTarget),
                        icon: const Icon(Icons.help_outline_rounded, size: 18),
                        label: const Text(AppStrings.whyThisAmount),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        if (completedSettlements.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            '${AppStrings.completedSettlementsTitle} (${completedSettlements.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ...completedSettlements.map((settlement) {
            final targetSplit = data.splits
                .where((s) => s.expenseId == settlement.id)
                .firstOrNull;
            final fromLabel = memberLabels[settlement.payerMemberId] ?? 'Üye';
            final toLabel = targetSplit == null
                ? 'Üye'
                : (memberLabels[targetSplit.memberId] ?? 'Üye');
            final canCancel = data.canCancelSettlement(settlement, uid);
            final isBusy = _processingIds.contains(settlement.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md + 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '$fromLabel → $toLabel',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            formatCurrency(settlement.totalAmount),
                            style: AppTypography.amountSmall(
                              context,
                              color: AppTheme.neutralFor(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${settlement.title} • ${formatDate(settlement.date)}',
                        style: AppTypography.mutedCaption(context),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      PaymentDetailsSection(
                        paymentMethod: settlement.paymentMethod,
                        paymentNote: settlement.paymentNote,
                        paymentReceiptPath: settlement.paymentReceiptPath,
                        repository: widget.repository,
                        compact: true,
                      ),
                      if (canCancel) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Semantics(
                            button: true,
                            label: '$fromLabel ödeme kaydını iptal et',
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                foregroundColor: theme.colorScheme.error,
                              ),
                              onPressed: isBusy
                                  ? null
                                  : () => _confirmCancelSettlement(
                                      context,
                                      settlement,
                                    ),
                              icon: isBusy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.undo_rounded, size: 18),
                              label: const Text(AppStrings.cancelSettlement),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _PaymentMethodAndReceiptFields extends StatelessWidget {
  const _PaymentMethodAndReceiptFields({
    required this.selectedMethod,
    required this.onMethodChanged,
    required this.noteController,
    required this.receiptPath,
    required this.onPickReceipt,
    required this.onClearReceipt,
  });

  final PaymentMethod selectedMethod;
  final ValueChanged<PaymentMethod> onMethodChanged;
  final TextEditingController noteController;
  final String? receiptPath;
  final VoidCallback onPickReceipt;
  final VoidCallback onClearReceipt;

  IconData _iconFor(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.transfer => Icons.account_balance_outlined,
      PaymentMethod.other => Icons.receipt_outlined,
    };
  }

  String _labelFor(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.cash => AppStrings.paymentMethodCash,
      PaymentMethod.transfer => AppStrings.paymentMethodTransfer,
      PaymentMethod.other => AppStrings.paymentMethodOther,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasReceipt = receiptPath != null && receiptPath!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppStrings.paymentMethodLabel,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: PaymentMethod.values.map((method) {
            final selected = method == selectedMethod;
            return ChoiceChip(
              avatar: Icon(_iconFor(method), size: 18),
              label: Text(_labelFor(method)),
              selected: selected,
              onSelected: (_) => onMethodChanged(method),
            );
          }).toList(),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: noteController,
          maxLength: 240,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: AppStrings.paymentNoteLabel,
            hintText: AppStrings.paymentNoteHint,
            prefixIcon: Icon(Icons.note_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onPickReceipt,
              icon: Icon(
                hasReceipt
                    ? Icons.check_circle_outline_rounded
                    : Icons.add_photo_alternate_outlined,
                size: 18,
              ),
              label: Text(
                hasReceipt
                    ? AppStrings.changePaymentReceipt
                    : AppStrings.addPaymentReceipt,
              ),
            ),
            if (hasReceipt)
              InputChip(
                avatar: const Icon(Icons.receipt_long_outlined, size: 16),
                label: const Text(AppStrings.paymentReceiptSelected),
                onDeleted: onClearReceipt,
                deleteButtonTooltipMessage: AppStrings.removePaymentReceipt,
              ),
          ],
        ),
      ],
    );
  }
}

class _GuestSettlementSheet extends StatefulWidget {
  const _GuestSettlementSheet({
    required this.transfer,
    required this.fromLabel,
    required this.toLabel,
    required this.onPickReceipt,
    required this.onRecord,
  });

  final DebtTransfer transfer;
  final String fromLabel;
  final String toLabel;
  final PaymentReceiptPicker onPickReceipt;
  final Future<void> Function(_PaymentDetailsInput input) onRecord;

  @override
  State<_GuestSettlementSheet> createState() => _GuestSettlementSheetState();
}

class _GuestSettlementSheetState extends State<_GuestSettlementSheet> {
  late final TextEditingController _amountController;
  final TextEditingController _noteController = TextEditingController();
  PaymentMethod _selectedMethod = PaymentMethod.cash;
  String? _localReceiptPath;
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
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt() async {
    final path = await widget.onPickReceipt();
    if (path == null || !mounted) return;
    setState(() => _localReceiptPath = path);
  }

  int? get _enteredKurus {
    final parsed = parseAmount(_amountController.text);
    if (parsed == null) return null;
    return DebtSimplifier.toKurus(parsed);
  }

  String? get _validationError {
    final kurus = _enteredKurus;
    if (kurus == null || kurus <= 0) {
      return AppStrings.paymentAmountPositiveError;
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
      await widget.onRecord(
        _PaymentDetailsInput(
          amount: DebtSimplifier.fromKurus(kurus),
          paymentMethod: _selectedMethod,
          paymentNote: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          localReceiptPath: _localReceiptPath,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.recordGuestPaymentTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.xs + 2),
            Text(
              '${widget.fromLabel} → ${widget.toLabel} • '
              '${AppStrings.remainingDebtLabel}: '
              '${formatCurrency(widget.transfer.amount)}',
              style: AppTheme.tabularStyle(
                theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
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
                labelText: AppStrings.amountToRecordLabel,
                errorText: errorText,
                suffixText: isPartial
                    ? AppStrings.partialPaymentStatus
                    : AppStrings.fullPaymentLabel,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
                borderRadius: AppRadii.buttonBorder,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.amountToRecordShort,
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        formatCurrency(DebtSimplifier.fromKurus(validPayKurus)),
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.neutralFor(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        AppStrings.remainingDebtLabel,
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        formatCurrency(
                          DebtSimplifier.fromKurus(remainingKurus),
                        ),
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            color: remainingKurus > 0
                                ? AppTheme.negativeFor(context)
                                : AppTheme.neutralFor(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _PaymentMethodAndReceiptFields(
              selectedMethod: _selectedMethod,
              onMethodChanged: (method) =>
                  setState(() => _selectedMethod = method),
              noteController: _noteController,
              receiptPath: _localReceiptPath,
              onPickReceipt: _pickReceipt,
              onClearReceipt: () => setState(() => _localReceiptPath = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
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
                    ? AppStrings.recordPartialPayment
                    : AppStrings.recordPayment,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IbanPaymentSheet extends StatefulWidget {
  const _IbanPaymentSheet({
    required this.transfer,
    required this.creditorProfile,
    required this.onPickReceipt,
    required this.onMarkPaid,
  });

  final DebtTransfer transfer;
  final UserProfile? creditorProfile;
  final PaymentReceiptPicker onPickReceipt;
  final Future<void> Function(_PaymentDetailsInput input) onMarkPaid;

  @override
  State<_IbanPaymentSheet> createState() => _IbanPaymentSheetState();
}

class _IbanPaymentSheetState extends State<_IbanPaymentSheet> {
  late final TextEditingController _amountController;
  final TextEditingController _noteController = TextEditingController();
  PaymentMethod _selectedMethod = PaymentMethod.transfer;
  String? _localReceiptPath;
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
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt() async {
    final path = await widget.onPickReceipt();
    if (path == null || !mounted) return;
    setState(() => _localReceiptPath = path);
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
      await widget.onMarkPaid(
        _PaymentDetailsInput(
          amount: DebtSimplifier.fromKurus(kurus),
          paymentMethod: _selectedMethod,
          paymentNote: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          localReceiptPath: _localReceiptPath,
        ),
      );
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
                            color: AppTheme.neutralFor(context),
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
                                : AppTheme.neutralFor(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            IbanPaymentCard(
              creditorProfile: creditorProfile,
              amountKurus: validPayKurus,
              amountEnabled: errorText == null,
            ),
            const SizedBox(height: 14),
            _PaymentMethodAndReceiptFields(
              selectedMethod: _selectedMethod,
              onMethodChanged: (method) =>
                  setState(() => _selectedMethod = method),
              noteController: _noteController,
              receiptPath: _localReceiptPath,
              onPickReceipt: _pickReceipt,
              onClearReceipt: () => setState(() => _localReceiptPath = null),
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
