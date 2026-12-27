import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/activity_log.dart';
import '../models/payment_method.dart';
import '../models/shared_group.dart';
import '../services/activity_feed_formatter.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/member_display_helper.dart';
import '../services/pending_approvals_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';
import '../widgets/payment_details_section.dart';
import '../widgets/status_badge.dart';

class ActivityFeedScreen extends StatefulWidget {
  const ActivityFeedScreen({
    super.key,
    required this.repository,
    this.onPendingCountChanged,
    this.nowProvider,
  });

  final OrtakRepository repository;
  final ValueChanged<int>? onPendingCountChanged;
  final DateTime Function()? nowProvider;

  @override
  State<ActivityFeedScreen> createState() => _ActivityFeedScreenState();
}

class _PendingApprovalItem {
  const _PendingApprovalItem({
    required this.groupName,
    required this.fromName,
    required this.request,
    required this.isPartial,
    required this.remainingAfterKurus,
  });

  final String groupName;
  final String fromName;
  final SettlementRequestInfo request;
  final bool isPartial;
  final int remainingAfterKurus;
}

class _SettlementLogMeta {
  const _SettlementLogMeta({
    required this.paymentMethod,
    this.paymentNote,
    this.paymentReceiptPath,
  });

  final PaymentMethod paymentMethod;
  final String? paymentNote;
  final String? paymentReceiptPath;
}

class _ActivityFeedScreenState extends State<ActivityFeedScreen> {
  List<ActivityLog> _logs = const [];
  Map<String, String> _groupNamesById = const {};
  String? _currentUserFullName;
  Map<String, _SettlementLogMeta> _settlementMetaByLogId = const {};
  List<_PendingApprovalItem> _pendingApprovals = const [];
  List<PendingGuestClaimItem> _pendingGuestClaims = const [];
  final Set<String> _processingIds = {};
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final logs = await widget.repository.getAllActivityLogs();
      final groups = await widget.repository.getGroupsWithDetails(
        includeArchived: true,
      );
      final profile = await widget.repository.getMyProfile();
      final uid = widget.repository.currentUserId;
      final groupNames = <String, String>{
        for (final g in groups) g.group.id: g.group.name,
      };
      String? resolvedUserName = profile?.fullName.trim();
      if ((resolvedUserName == null || resolvedUserName.isEmpty) &&
          uid != null) {
        for (final g in groups) {
          final me = g.members.where((m) => m.userId == uid).firstOrNull;
          if (me != null && me.displayName.trim().isNotEmpty) {
            resolvedUserName = me.displayName.trim();
            break;
          }
        }
      }
      final pending = <_PendingApprovalItem>[];

      if (uid != null) {
        for (final detail in groups) {
          final memberMap = {for (final m in detail.members) m.id: m};
          final memberLabels = MemberDisplayHelper.buildLabels(
            members: detail.members,
            currentUserId: uid,
            profiles: detail.memberProfiles,
          );
          final summary = DebtSimplifier.simplify(
            members: detail.members,
            expenses: detail.expenses,
            splits: detail.splits,
          );
          for (final req in detail.settlementRequests) {
            if (!req.isPending) continue;
            final toMember = memberMap[req.toMemberId];
            final fromMember = memberMap[req.fromMemberId];
            if (toMember?.userId == uid && fromMember?.userId != uid) {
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
              pending.add(
                _PendingApprovalItem(
                  groupName: detail.group.name,
                  fromName: memberLabels[req.fromMemberId] ?? 'Üye',
                  request: req,
                  isPartial: isPartial,
                  remainingAfterKurus: openDebtKurus - reqKurus,
                ),
              );
            }
          }
        }
      }

      final pendingClaims =
          PendingApprovalsCalculator.extractPendingGuestClaims(
            groups: groups,
            currentUserId: uid,
          );
      final metaByLogId = _matchSettlementMeta(logs, groups);

      if (!mounted) return;
      setState(() {
        _logs = logs;
        _groupNamesById = groupNames;
        _currentUserFullName = resolvedUserName;
        _settlementMetaByLogId = metaByLogId;
        _pendingApprovals = pending;
        _pendingGuestClaims = pendingClaims;
        _isLoading = false;
        _errorMessage = null;
      });
      widget.onPendingCountChanged?.call(pending.length + pendingClaims.length);
    } on OrtakException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    }
  }

  Future<void> _approve(SettlementRequestInfo request) async {
    if (_processingIds.contains(request.id)) return;
    setState(() => _processingIds.add(request.id));
    try {
      await widget.repository.approveSettlementRequest(request.id);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Ödeme onaylandı.')));
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(request.id));
      }
    }
  }

  Future<void> _reject(SettlementRequestInfo request) async {
    if (_processingIds.contains(request.id)) return;
    setState(() => _processingIds.add(request.id));
    try {
      await widget.repository.rejectSettlementRequest(request.id);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Ödeme reddedildi.')));
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(request.id));
      }
    }
  }

  Future<void> _approveGuestClaim(PendingGuestClaimItem item) async {
    final claimId = item.claim.id;
    if (_processingIds.contains(claimId)) return;
    setState(() => _processingIds.add(claimId));
    try {
      await widget.repository.approveGuestClaim(claimId);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.guestClaimApprovedMessage)),
      );
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(claimId));
      }
    }
  }

  Future<void> _rejectGuestClaim(PendingGuestClaimItem item) async {
    final claimId = item.claim.id;
    if (_processingIds.contains(claimId)) return;
    setState(() => _processingIds.add(claimId));
    try {
      await widget.repository.rejectGuestClaim(claimId);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.guestClaimRejectedMessage)),
      );
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(claimId));
      }
    }
  }

  Map<String, _SettlementLogMeta> _matchSettlementMeta(
    List<ActivityLog> logs,
    List<SharedGroupDetailData> groups,
  ) {
    final byGroup = {for (final g in groups) g.group.id: g};
    final result = <String, _SettlementLogMeta>{};

    for (final log in logs) {
      if (log.amount == null) continue;
      final group = byGroup[log.groupId];
      if (group == null) continue;
      final logKurus = DebtSimplifier.toKurus(log.amount!);

      if (log.actionType == 'settlement_requested') {
        final candidates =
            group.settlementRequests
                .where((r) => DebtSimplifier.toKurus(r.amount) == logKurus)
                .toList()
              ..sort(
                (a, b) => a.createdAt
                    .difference(log.createdAt)
                    .abs()
                    .compareTo(b.createdAt.difference(log.createdAt).abs()),
              );
        if (candidates.isNotEmpty) {
          final match = candidates.first;
          result[log.id] = _SettlementLogMeta(
            paymentMethod: match.paymentMethod,
            paymentNote: match.paymentNote,
            paymentReceiptPath: match.paymentReceiptPath,
          );
        }
      } else if (log.actionType == 'settlement_approved' ||
          log.actionType == 'guest_settlement_recorded') {
        final candidates =
            group.expenses
                .where(
                  (e) =>
                      e.isSettlement &&
                      DebtSimplifier.toKurus(e.totalAmount) == logKurus,
                )
                .toList()
              ..sort(
                (a, b) => a.createdAt
                    .difference(log.createdAt)
                    .abs()
                    .compareTo(b.createdAt.difference(log.createdAt).abs()),
              );
        if (candidates.isNotEmpty) {
          final match = candidates.first;
          result[log.id] = _SettlementLogMeta(
            paymentMethod: match.paymentMethod,
            paymentNote: match.paymentNote,
            paymentReceiptPath: match.paymentReceiptPath,
          );
        }
      }
    }
    return result;
  }

  IconData _iconFor(String actionType) {
    return switch (actionType) {
      'expense_added' => Icons.receipt_long_outlined,
      'expense_edited' => Icons.edit_outlined,
      'expense_deleted' => Icons.delete_outline_rounded,
      'expense_restored' => Icons.restore_rounded,
      'member_joined' => Icons.person_add_alt_1_outlined,
      'settlement_requested' => Icons.hourglass_top_rounded,
      'settlement_approved' => Icons.check_circle_outline_rounded,
      'settlement_rejected' => Icons.cancel_outlined,
      'guest_settlement_recorded' => Icons.payments_outlined,
      'settlement_cancelled' => Icons.undo_rounded,
      'group_created' => Icons.groups_outlined,
      'group_archived' => Icons.archive_outlined,
      'ownership_transferred' => Icons.swap_horiz_rounded,
      'member_left' => Icons.logout_rounded,
      'guest_claim_requested' => Icons.person_search_outlined,
      'guest_claim_approved' => Icons.verified_user_outlined,
      'guest_claim_rejected' => Icons.person_off_outlined,
      'recurring_expense_generated' => Icons.autorenew_rounded,
      _ => Icons.notifications_none_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Akış')),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null
          ? OrtakErrorView(
              message: _errorMessage!,
              onRetry: () {
                setState(() => _isLoading = true);
                _loadData();
              },
            )
          : (_logs.isEmpty &&
                _pendingApprovals.isEmpty &&
                _pendingGuestClaims.isEmpty)
          ? const FintechEmptyState(
              icon: Icons.timeline_rounded,
              title: 'Henüz hareket yok',
              subtitle:
                  'Gruplara eklenen harcamalar, katılımlar ve ödeme onayları '
                  'kronolojik olarak burada listelenir.',
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  if (_pendingApprovals.isNotEmpty) ...[
                    Text(
                      'Onayınızı Bekleyen Ödemeler (${_pendingApprovals.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._pendingApprovals.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          color: colorScheme.primary.withValues(alpha: 0.06),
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
                                      item.isPartial
                                          ? '${item.fromName} kısmi ödeme bildirdi'
                                          : '${item.fromName} ödeme bildirdi',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      formatCurrency(item.request.amount),
                                      style: AppTypography.amountSmall(
                                        context,
                                        color: AppTheme.neutralFor(context),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    item.isPartial
                                        ? OrtakStatusBadge.partial(
                                            compact: true,
                                          )
                                        : OrtakStatusBadge.pending(
                                            compact: true,
                                          ),
                                    Text(
                                      item.isPartial
                                          ? '${item.groupName} • ${AppStrings.remainingDebtLabel}: '
                                                '${formatCurrency(DebtSimplifier.fromKurus(item.remainingAfterKurus))}'
                                          : item.groupName,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                PaymentDetailsSection(
                                  paymentMethod: item.request.paymentMethod,
                                  paymentNote: item.request.paymentNote,
                                  paymentReceiptPath:
                                      item.request.paymentReceiptPath,
                                  repository: widget.repository,
                                  compact: true,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    TextButton(
                                      onPressed:
                                          _processingIds.contains(
                                            item.request.id,
                                          )
                                          ? null
                                          : () => _reject(item.request),
                                      child: const Text(AppStrings.reject),
                                    ),
                                    FilledButton(
                                      onPressed:
                                          _processingIds.contains(
                                            item.request.id,
                                          )
                                          ? null
                                          : () => _approve(item.request),
                                      child: const Text(AppStrings.approve),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_pendingGuestClaims.isNotEmpty) ...[
                    Text(
                      '${AppStrings.pendingGuestClaimsHeader} (${_pendingGuestClaims.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._pendingGuestClaims.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          color: colorScheme.primary.withValues(alpha: 0.06),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.requesterLabel}, "${item.guestLabel}" kaydının kendisine ait olduğunu bildirdi.',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    OrtakStatusBadge.pending(compact: true),
                                    Text(
                                      item.group.name,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    TextButton(
                                      onPressed:
                                          _processingIds.contains(item.claim.id)
                                          ? null
                                          : () => _rejectGuestClaim(item),
                                      child: const Text(AppStrings.reject),
                                    ),
                                    FilledButton(
                                      onPressed:
                                          _processingIds.contains(item.claim.id)
                                          ? null
                                          : () => _approveGuestClaim(item),
                                      child: const Text(AppStrings.approve),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_logs.isNotEmpty) ...[
                    Builder(
                      builder: (context) {
                        final now = (widget.nowProvider ?? DateTime.now)();
                        final dayGroups = ActivityFeedFormatter.groupByDay(
                          _logs,
                          now: now,
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var g = 0; g < dayGroups.length; g++) ...[
                              if (g > 0) const SizedBox(height: AppSpacing.md),
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Text(
                                  dayGroups[g].header,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              ...dayGroups[g].logs.map((log) {
                                final meta = _settlementMetaByLogId[log.id];
                                final groupName =
                                    _groupNamesById[log.groupId] ??
                                    AppStrings.defaultGroupLabel;
                                final description =
                                    ActivityFeedFormatter.formatDescriptionForUser(
                                      log,
                                      currentUserFullName: _currentUserFullName,
                                    );
                                final relativeTime =
                                    ActivityFeedFormatter.formatRelativeTime(
                                      log.createdAt,
                                      now: now,
                                    );
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Card(
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: colorScheme.primary
                                            .withValues(alpha: 0.12),
                                        foregroundColor: colorScheme.primary,
                                        child: Icon(
                                          _iconFor(log.actionType),
                                          size: 20,
                                        ),
                                      ),
                                      title: Text(
                                        description,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 2),
                                          Wrap(
                                            spacing: AppSpacing.sm,
                                            runSpacing: 2,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.groups_outlined,
                                                    size: 14,
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    groupName,
                                                    style: theme
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                              Text(
                                                '• $relativeTime',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          if (meta != null) ...[
                                            const SizedBox(
                                              height: AppSpacing.xs,
                                            ),
                                            PaymentDetailsSection(
                                              paymentMethod: meta.paymentMethod,
                                              paymentNote: meta.paymentNote,
                                              paymentReceiptPath:
                                                  meta.paymentReceiptPath,
                                              repository: widget.repository,
                                              compact: true,
                                            ),
                                          ],
                                        ],
                                      ),
                                      trailing: log.amount == null
                                          ? null
                                          : Text(
                                              formatCurrency(log.amount!),
                                              style: AppTypography.amountSmall(
                                                context,
                                                color: AppTheme.neutralFor(
                                                  context,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
