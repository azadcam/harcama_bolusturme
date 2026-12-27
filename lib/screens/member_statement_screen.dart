import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/member_display_helper.dart';
import '../services/member_statement_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/status_badge.dart';

class MemberStatementScreen extends StatelessWidget {
  const MemberStatementScreen({
    super.key,
    required this.data,
    required this.member,
    this.currentUserId,
  });

  final SharedGroupDetailData data;
  final SharedGroupMember member;
  final String? currentUserId;

  String _formatSigned(int kurus) {
    final prefix = kurus > 0 ? '+' : '';
    return '$prefix${formatCurrency(DebtSimplifier.fromKurus(kurus))}';
  }

  Widget _badgeForBalance(int kurus) {
    if (kurus > 0) return OrtakStatusBadge.receivable(compact: true);
    if (kurus < 0) return OrtakStatusBadge.debt(compact: true);
    return OrtakStatusBadge.settled(compact: true);
  }

  ({IconData icon, String label}) _entryMeta(
    MemberStatementEntry entry,
    Map<String, String> memberLabels,
  ) {
    final counterparty = entry.counterpartyMemberId == null
        ? null
        : memberLabels[entry.counterpartyMemberId!];
    return switch (entry.type) {
      StatementEntryType.expensePaid => (
        icon: Icons.receipt_long_outlined,
        label: AppStrings.statementEntryPaid,
      ),
      StatementEntryType.expenseShare => (
        icon: Icons.pie_chart_outline_rounded,
        label: AppStrings.statementEntryShare,
      ),
      StatementEntryType.settlementSent => (
        icon: Icons.north_east_rounded,
        label: counterparty == null
            ? AppStrings.statementEntrySentPayment
            : '${AppStrings.statementEntrySentPayment} → $counterparty',
      ),
      StatementEntryType.settlementReceived => (
        icon: Icons.south_west_rounded,
        label: counterparty == null
            ? AppStrings.statementEntryReceivedPayment
            : '$counterparty → ${AppStrings.statementEntryReceivedPayment}',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statement = MemberStatementCalculator.build(
      member: member,
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: currentUserId,
      profiles: data.memberProfiles,
      includeLeftTag: true,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: data.members,
      paletteLength: context.appColors.avatarPalette.length,
    );
    final memberLabel = memberLabels[member.id] ?? member.displayName;
    final netColor = AppTheme.balanceColorFor(
      context,
      statement.netBalanceKurus,
    );
    final neutralColor = AppTheme.neutralFor(context);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.whyThisAmount)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxxl,
        ),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MemberAvatar(
                        name: member.displayName,
                        colorIndex: colorIndices[member.id] ?? 0,
                        radius: 20,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              memberLabel,
                              style: AppTypography.cardTitle(context),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              AppStrings.memberStatementTitle,
                              style: AppTypography.mutedCaption(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatSigned(statement.netBalanceKurus),
                        style: AppTypography.amountLarge(
                          context,
                          color: netColor,
                        ),
                      ),
                      _badgeForBalance(statement.netBalanceKurus),
                    ],
                  ),
                  const Divider(height: AppSpacing.xxl),
                  _SummaryMetricRow(
                    label: AppStrings.statementPaidExpenses,
                    value:
                        '+${formatCurrency(DebtSimplifier.fromKurus(statement.totalPaidKurus))}',
                    valueColor: neutralColor,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _SummaryMetricRow(
                    label: AppStrings.statementOwnShares,
                    value:
                        '-${formatCurrency(DebtSimplifier.fromKurus(statement.totalShareKurus))}',
                    valueColor: neutralColor,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _SummaryMetricRow(
                    label: AppStrings.statementSentPayments,
                    value:
                        '+${formatCurrency(DebtSimplifier.fromKurus(statement.totalSettlementSentKurus))}',
                    valueColor: neutralColor,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _SummaryMetricRow(
                    label: AppStrings.statementReceivedPayments,
                    value:
                        '-${formatCurrency(DebtSimplifier.fromKurus(statement.totalSettlementReceivedKurus))}',
                    valueColor: neutralColor,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.alt_route_rounded,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          AppStrings.statementChainTitle,
                          style: AppTypography.sectionTitle(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    AppStrings.statementChainExplanation,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    AppStrings.statementGroupBalancesTitle,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final m in data.members) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            memberLabels[m.id] ?? m.displayName,
                            style: TextStyle(
                              fontWeight: m.id == member.id
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          Text(
                            _formatSigned(
                              statement.groupNetBalancesKurus[m.id] ?? 0,
                            ),
                            style: AppTypography.amountSmall(
                              context,
                              color: AppTheme.balanceColorFor(
                                context,
                                statement.groupNetBalancesKurus[m.id] ?? 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: AppSpacing.xl),
                  Text(
                    AppStrings.statementTransfersTitle,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (statement.allGroupTransfers.isEmpty)
                    Text(
                      AppStrings.statementNoTransfers,
                      style: AppTypography.mutedCaption(context),
                    )
                  else
                    for (final transfer in statement.allGroupTransfers)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        child: Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${memberLabels[transfer.fromMember.id] ?? transfer.fromMember.displayName} → '
                              '${memberLabels[transfer.toMember.id] ?? transfer.toMember.displayName}',
                              style: TextStyle(
                                fontWeight:
                                    transfer.fromMember.id == member.id ||
                                        transfer.toMember.id == member.id
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            Text(
                              formatCurrency(transfer.amount),
                              style: AppTypography.amountSmall(
                                context,
                                color: neutralColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            AppStrings.statementBreakdownTitle,
            style: AppTypography.sectionTitle(context),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (statement.entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xxl),
                child: FintechEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: AppStrings.statementEmpty,
                  subtitle: AppStrings.statementHowCalculatedTitle,
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < statement.entries.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Builder(
                      builder: (context) {
                        final entry = statement.entries[i];
                        final meta = _entryMeta(entry, memberLabels);
                        final runningColor = AppTheme.balanceColorFor(
                          context,
                          entry.runningBalanceKurus,
                        );
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.md,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: neutralColor.withValues(
                                  alpha: 0.12,
                                ),
                                foregroundColor: neutralColor,
                                child: Icon(meta.icon, size: 16),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: AppSpacing.sm,
                                      runSpacing: AppSpacing.xs,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          entry.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          _formatSigned(entry.deltaKurus),
                                          style: AppTypography.amountSmall(
                                            context,
                                            color: neutralColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      '${meta.label} • ${formatDate(entry.date)}',
                                      style: AppTypography.mutedCaption(
                                        context,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Wrap(
                                      spacing: AppSpacing.xs,
                                      runSpacing: AppSpacing.xs,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '${AppStrings.statementRunningBalance}:',
                                          style: AppTypography.mutedCaption(
                                            context,
                                          ),
                                        ),
                                        Text(
                                          _formatSigned(
                                            entry.runningBalanceKurus,
                                          ),
                                          style: AppTypography.tabular(
                                            theme.textTheme.bodySmall?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: runningColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryMetricRow extends StatelessWidget {
  const _SummaryMetricRow({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        Text(
          value,
          style: AppTypography.amountSmall(context, color: valueColor),
        ),
      ],
    );
  }
}
