import 'package:material_ui/material_ui.dart';

import '../data/ortak_repository.dart';
import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import 'shared_group_detail_screen.dart';

class SharedGroupsScreen extends StatefulWidget {
  const SharedGroupsScreen({super.key, required this.repository});

  final OrtakRepository repository;

  @override
  State<SharedGroupsScreen> createState() => _SharedGroupsScreenState();
}

class _SharedGroupsScreenState extends State<SharedGroupsScreen> {
  List<SharedGroupDetailData> _groups = const [];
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
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _isLoading = false;
        _errorMessage = null;
      });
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
    final summary = DebtSimplifier.simplifyShared(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    return summary.netBalancesByMemberId[myMember.id] ?? 0;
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
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        setState(() => _isLoading = true);
                        _loadGroups();
                      },
                      child: const Text('Tekrar Dene'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadGroups,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  _OverallSummaryCard(
                    receivable: totalReceivable,
                    debt: totalDebt,
                    net: netTotal,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Aktif'),
                        selected: !_showArchived,
                        onSelected: (_) =>
                            setState(() => _showArchived = false),
                      ),
                      const SizedBox(width: 8),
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
                          : 'Henüz aktif grubunuz yok',
                      subtitle: _showArchived
                          ? 'Arşivlediğiniz gruplar burada görünür.'
                          : 'Yeni bir grup oluşturun veya 6 haneli davet kodu '
                                'ile mevcut bir gruba katılın.',
                      action: _showArchived
                          ? null
                          : FilledButton.icon(
                              onPressed: _showCreateGroupSheet,
                              icon: const Icon(Icons.add),
                              label: const Text('Yeni Grup Oluştur'),
                            ),
                    )
                  else
                    ...filtered.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _GroupCard(
                          data: item,
                          myBalance: _myBalanceIn(item),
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
    final netKurus = DebtSimplifier.toKurus(net);
    final netColor = netKurus > 0
        ? posColor
        : netKurus < 0
        ? negColor
        : theme.colorScheme.onSurface;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Genel Durum',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${netKurus > 0 ? '+' : ''}${formatCurrency(net)}',
              style: AppTheme.tabularStyle(
                theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: netColor,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Toplam Alacak',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatCurrency(receivable),
                        style: AppTheme.tabularStyle(
                          TextStyle(
                            color: posColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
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
                    padding: const EdgeInsets.only(left: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Toplam Borç',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatCurrency(debt),
                          style: AppTheme.tabularStyle(
                            TextStyle(
                              color: negColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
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
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.data,
    required this.myBalance,
    required this.onTap,
  });

  final SharedGroupDetailData data;
  final double myBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalExpenseKurus = data.expenses
        .where((e) => !e.isSettlement)
        .fold<int>(0, (sum, e) => sum + DebtSimplifier.toKurus(e.totalAmount));
    final totalExpense = DebtSimplifier.fromKurus(totalExpenseKurus);
    final balanceKurus = DebtSimplifier.toKurus(myBalance);
    final balanceColor = balanceKurus > 0
        ? AppTheme.positiveFor(context)
        : balanceKurus < 0
        ? AppTheme.negativeFor(context)
        : theme.colorScheme.onSurfaceVariant;
    final balanceLabel = balanceKurus > 0
        ? '+${formatCurrency(myBalance)}'
        : balanceKurus < 0
        ? formatCurrency(myBalance)
        : 'Dengede';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      data.group.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    balanceLabel,
                    style: AppTheme.tabularStyle(
                      TextStyle(
                        color: balanceColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  MemberAvatarStack(
                    names:
                        (data.members.where((m) => m.isActive).isNotEmpty
                                ? data.members.where((m) => m.isActive)
                                : data.members)
                            .map((m) => m.displayName)
                            .toList(),
                  ),
                  Text(
                    'Toplam: ${formatCurrency(totalExpense)}',
                    style: AppTheme.tabularStyle(
                      theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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
  final Set<String> _selectedFriendIds = {};
  final List<String> _guestNames = [];
  bool _isSaving = false;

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
        ...widget.friends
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
            if (widget.friends.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Arkadaşlardan Seç',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.friends.map((f) {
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
