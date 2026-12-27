import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/pending_approvals_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';
import '../widgets/status_badge.dart';
import 'activity_feed_screen.dart';
import 'add_person_screen.dart';
import 'shared_group_detail_screen.dart';

class SharedGroupsScreen extends StatefulWidget {
  const SharedGroupsScreen({
    super.key,
    required this.repository,
    this.onOpenPendingApprovals,
    this.onPendingCountChanged,
  });

  final OrtakRepository repository;
  final VoidCallback? onOpenPendingApprovals;
  final ValueChanged<int>? onPendingCountChanged;

  @override
  State<SharedGroupsScreen> createState() => _SharedGroupsScreenState();
}

class _SharedGroupsScreenState extends State<SharedGroupsScreen> {
  List<SharedGroupDetailData> _groups = const [];
  int _pendingApprovalsCount = 0;
  bool _showArchived = false;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    try {
      final groups = await widget.repository.getGroupsWithDetails(
        includeArchived: true,
      );
      final pendingSummary = PendingApprovalsCalculator.summarize(
        groups: groups,
        currentUserId: widget.repository.currentUserId,
      );
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _pendingApprovalsCount = pendingSummary.totalCount;
        _isLoading = false;
        _errorMessage = null;
      });
      widget.onPendingCountChanged?.call(pendingSummary.totalCount);
    } on OrtakException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    }
  }

  double _myBalanceIn(SharedGroupDetailData data) {
    final uid = widget.repository.currentUserId;
    if (uid == null) return 0;
    final myMember = data.members.where((m) => m.userId == uid).firstOrNull;
    if (myMember == null) return 0;
    final summary = DebtSimplifier.simplify(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    return summary.netBalancesByMemberId[myMember.id] ?? 0;
  }

  Future<void> _openPendingApprovals() async {
    final callback = widget.onOpenPendingApprovals;
    if (callback != null) {
      callback();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ActivityFeedScreen(repository: widget.repository),
      ),
    );
    await _loadGroups();
  }

  Future<void> _openGroup(SharedGroup group) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SharedGroupDetailScreen(
          initialGroup: group,
          repository: widget.repository,
        ),
      ),
    );
    await _loadGroups();
  }

  Future<void> _showJoinByCodeDialog() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _JoinGroupCodeDialog(),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;

    try {
      final group = await widget.repository.joinGroupByInviteCode(code);
      if (!mounted) return;
      await _loadGroups();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${group.name}" grubuna katıldınız.')),
      );
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _showCreateGroupSheet() async {
    final friends = await widget.repository.getFriends();
    if (!mounted) return;
    final created = await showModalBottomSheet<SharedGroup>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _CreateSharedGroupSheet(
        friends: friends,
        repository: widget.repository,
      ),
    );
    if (created != null) {
      await _loadGroups();
      if (!mounted) return;
      await _openGroup(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeGroups = _groups.where((g) => !g.group.isArchived).toList();
    final filtered = _groups
        .where((g) => g.group.isArchived == _showArchived)
        .toList();

    var totalReceivableKurus = 0;
    var totalDebtKurus = 0;
    for (final g in activeGroups) {
      final balKurus = DebtSimplifier.toKurus(_myBalanceIn(g));
      if (balKurus > 0) totalReceivableKurus += balKurus;
      if (balKurus < 0) totalDebtKurus += -balKurus;
    }
    final totalReceivable = DebtSimplifier.fromKurus(totalReceivableKurus);
    final totalDebt = DebtSimplifier.fromKurus(totalDebtKurus);
    final netTotal = DebtSimplifier.fromKurus(
      totalReceivableKurus - totalDebtKurus,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ortak',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            onPressed: _showJoinByCodeDialog,
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
            label: const Text('Kodla Katıl'),
          ),
          IconButton(
            tooltip: 'Yeni grup oluştur',
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: _showCreateGroupSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null
          ? OrtakErrorView(
              message: _errorMessage!,
              onRetry: () {
                setState(() => _isLoading = true);
                _loadGroups();
              },
            )
          : RefreshIndicator(
              onRefresh: _loadGroups,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  if (_pendingApprovalsCount > 0) ...[
                    _PendingApprovalsCard(
                      count: _pendingApprovalsCount,
                      onTap: _openPendingApprovals,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  _OverallSummaryCard(
                    receivable: totalReceivable,
                    debt: totalDebt,
                    net: netTotal,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Aktif'),
                        selected: !_showArchived,
                        onSelected: (_) =>
                            setState(() => _showArchived = false),
                      ),
                      ChoiceChip(
                        label: const Text('Arşivlenmiş'),
                        selected: _showArchived,
                        onSelected: (_) => setState(() => _showArchived = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (filtered.isEmpty)
                    FintechEmptyState(
                      icon: _showArchived
                          ? Icons.archive_outlined
                          : Icons.groups_outlined,
                      title: _showArchived
                          ? 'Arşivlenmiş grup yok'
                          : AppStrings.emptyActiveGroupsTitle,
                      subtitle: _showArchived
                          ? 'Arşivlediğiniz gruplar burada görünür.'
                          : AppStrings.emptyActiveGroupsSubtitle,
                      action: _showArchived
                          ? null
                          : Wrap(
                              alignment: WrapAlignment.center,
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                FilledButton.icon(
                                  key: const ValueKey(
                                    'empty-create-first-group',
                                  ),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: _showCreateGroupSheet,
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text(
                                    AppStrings.createFirstGroup,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const ValueKey('empty-join-by-code'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: _showJoinByCodeDialog,
                                  icon: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                  ),
                                  label: const Text(AppStrings.joinByCode),
                                ),
                              ],
                            ),
                    )
                  else
                    ...filtered.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _GroupCard(
                          data: item,
                          myBalance: _myBalanceIn(item),
                          currentUserId: widget.repository.currentUserId,
                          onTap: () => _openGroup(item.group),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _PendingApprovalsCard extends StatelessWidget {
  const _PendingApprovalsCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final title = AppStrings.pendingApprovalsBanner(count);

    return Semantics(
      button: true,
      label: '$title. ${AppStrings.pendingApprovalsActionHint}',
      child: Material(
        color: appColors.warningSurface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.cardBorder,
          side: BorderSide(color: appColors.warningBorder, width: 1),
        ),
        child: InkWell(
          borderRadius: AppRadii.cardBorder,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.pending_actions_rounded,
                    color: appColors.warningForeground,
                    size: 24,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: appColors.warningForeground,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.pendingApprovalsActionHint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: appColors.warningForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: appColors.warningForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverallSummaryCard extends StatelessWidget {
  const _OverallSummaryCard({
    required this.receivable,
    required this.debt,
    required this.net,
  });

  final double receivable;
  final double debt;
  final double net;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posColor = AppTheme.positiveFor(context);
    final negColor = AppTheme.negativeFor(context);
    final neutralColor = AppTheme.neutralFor(context);
    final netKurus = DebtSimplifier.toKurus(net);
    final receivableKurus = DebtSimplifier.toKurus(receivable);
    final debtKurus = DebtSimplifier.toKurus(debt);
    final netColor = AppTheme.balanceColorFor(context, netKurus);
    final receivableColor = receivableKurus > 0 ? posColor : neutralColor;
    final debtColor = debtKurus > 0 ? negColor : neutralColor;

    final badge = netKurus > 0
        ? OrtakStatusBadge.receivable(compact: true)
        : netKurus < 0
        ? OrtakStatusBadge.debt(compact: true)
        : OrtakStatusBadge.settled(compact: true);
    final formattedNet = '${netKurus > 0 ? '+' : ''}${formatCurrency(net)}';

    return Semantics(
      container: true,
      label:
          '${AppStrings.overallSummary}: $formattedNet. '
          '${AppStrings.totalReceivable}: ${formatCurrency(receivable)}. '
          '${AppStrings.totalDebt}: ${formatCurrency(debt)}.',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    AppStrings.overallSummary,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  badge,
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formattedNet,
                  style: AppTypography.amountLarge(context, color: netColor),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.totalReceivable,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatCurrency(receivable),
                            style: AppTypography.amountSmall(
                              context,
                              color: receivableColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 32,
                    color: theme.dividerTheme.color,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.totalDebt,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatCurrency(debt),
                              style: AppTypography.amountSmall(
                                context,
                                color: debtColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.data,
    required this.myBalance,
    required this.currentUserId,
    required this.onTap,
  });

  final SharedGroupDetailData data;
  final double myBalance;
  final String? currentUserId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalExpenseKurus = data.expenses
        .where((e) => !e.isSettlement)
        .fold<int>(0, (sum, e) => sum + DebtSimplifier.toKurus(e.totalAmount));
    final totalExpense = DebtSimplifier.fromKurus(totalExpenseKurus);
    final balanceKurus = DebtSimplifier.toKurus(myBalance);
    final balanceColor = AppTheme.balanceColorFor(context, balanceKurus);
    final neutralColor = AppTheme.neutralFor(context);
    final balanceLabel = balanceKurus > 0
        ? '+${formatCurrency(myBalance)}'
        : balanceKurus < 0
        ? formatCurrency(myBalance)
        : formatCurrency(0);
    final badge = balanceKurus > 0
        ? OrtakStatusBadge.receivable(compact: true)
        : balanceKurus < 0
        ? OrtakStatusBadge.debt(compact: true)
        : OrtakStatusBadge.settled(compact: true);
    final semanticStatus = balanceKurus > 0
        ? '${AppStrings.receivableStatus}: $balanceLabel'
        : balanceKurus < 0
        ? '${AppStrings.debtorStatus}: $balanceLabel'
        : '${AppStrings.settledStatus}: $balanceLabel';

    return Semantics(
      button: true,
      label:
          '${data.group.name}, $semanticStatus, ${AppStrings.totalExpenseLabel} ${formatCurrency(totalExpense)}',
      child: Card(
        child: InkWell(
          borderRadius: AppRadii.cardBorder,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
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
                      data.group.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      balanceLabel,
                      style: AppTypography.amountSmall(
                        context,
                        color: balanceColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                badge,
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MemberAvatarStack(
                      members:
                          (data.members.where((m) => m.isActive).isNotEmpty
                                  ? data.members.where((m) => m.isActive)
                                  : data.members)
                              .toList(),
                      currentUserId: currentUserId,
                      profiles: data.memberProfiles,
                    ),
                    Text(
                      '${AppStrings.totalExpenseLabel}: ${formatCurrency(totalExpense)}',
                      style: AppTypography.tabular(
                        theme.textTheme.bodySmall?.copyWith(
                          color: neutralColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JoinGroupCodeDialog extends StatefulWidget {
  const _JoinGroupCodeDialog();

  @override
  State<_JoinGroupCodeDialog> createState() => _JoinGroupCodeDialogState();
}

class _JoinGroupCodeDialogState extends State<_JoinGroupCodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Kod ile Gruba Katıl'),
      content: TextField(
        controller: _controller,
        textCapitalization: TextCapitalization.characters,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: '6 Haneli Davet Kodu',
          hintText: 'Örn. EV2026',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            final code = _controller.text.trim();
            if (code.isEmpty) return;
            Navigator.of(context).pop(code);
          },
          child: const Text('Katıl'),
        ),
      ],
    );
  }
}

class _CreateSharedGroupSheet extends StatefulWidget {
  const _CreateSharedGroupSheet({
    required this.friends,
    required this.repository,
  });

  final List<Friendship> friends;
  final OrtakRepository repository;

  @override
  State<_CreateSharedGroupSheet> createState() =>
      _CreateSharedGroupSheetState();
}

class _CreateSharedGroupSheetState extends State<_CreateSharedGroupSheet> {
  final _nameController = TextEditingController();
  final _guestController = TextEditingController();
  late List<Friendship> _friends;
  final Set<String> _selectedFriendIds = {};
  final List<String> _guestNames = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _friends = List<Friendship>.from(widget.friends);
  }

  Future<void> _openAddPerson() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddPersonScreen(repository: widget.repository),
      ),
    );
    try {
      final updatedFriends = await widget.repository.getFriends();
      if (!mounted) return;
      setState(() => _friends = updatedFriends);
    } on OrtakException {
      // Kişi listesi yenilenemezse mevcut listeyi koru.
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _guestController.dispose();
    super.dispose();
  }

  void _addGuest() {
    final name = _guestController.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _guestNames.add(name);
      _guestController.clear();
    });
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final drafts = <GroupMemberDraft>[
        ..._friends
            .where((f) => _selectedFriendIds.contains(f.friendId))
            .map(
              (f) =>
                  GroupMemberDraft(userId: f.friendId, displayName: f.fullName),
            ),
        ..._guestNames.map(
          (g) => GroupMemberDraft(displayName: g, isGuest: true),
        ),
      ];
      final group = await widget.repository.createGroup(
        name: name,
        initialMembers: drafts,
      );
      if (!mounted) return;
      Navigator.of(context).pop(group);
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Yeni Grup Oluştur',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Grup Adı',
                hintText: 'Örn. Ev Arkadaşları',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Kişilerden Seç',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _openAddPerson,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text(AppStrings.addPersonTitle),
                ),
              ],
            ),
            if (_friends.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _friends.map((f) {
                  final selected = _selectedFriendIds.contains(f.friendId);
                  return FilterChip(
                    label: Text(f.fullName),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          _selectedFriendIds.add(f.friendId);
                        } else {
                          _selectedFriendIds.remove(f.friendId);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Uygulamasız Misafir Üye Ekle',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _guestController,
                    decoration: const InputDecoration(
                      hintText: 'Örn. Can (Misafir)',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addGuest(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: _addGuest,
                  child: const Text('Ekle'),
                ),
              ],
            ),
            if (_guestNames.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _guestNames
                    .map(
                      (g) => InputChip(
                        label: Text(g),
                        onDeleted: () => setState(() => _guestNames.remove(g)),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isSaving ? null : _submit,
              child: const Text('Grubu Oluştur'),
            ),
          ],
        ),
      ),
    );
  }
}
