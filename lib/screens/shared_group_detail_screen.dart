import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../data/ortak_repository.dart';
import '../models/expense.dart';
import '../models/member.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/receipt_image_viewer.dart';
import 'shared_add_expense_screen.dart';
import 'stats_screen.dart';

class SharedGroupDetailScreen extends StatefulWidget {
  const SharedGroupDetailScreen({
    super.key,
    required this.initialGroup,
    required this.repository,
  });

  final SharedGroup initialGroup;
  final OrtakRepository repository;

  @override
  State<SharedGroupDetailScreen> createState() =>
      _SharedGroupDetailScreenState();
}

class _SharedGroupDetailScreenState extends State<SharedGroupDetailScreen> {
  SharedGroupDetailData? _data;
  bool _isLoading = true;
  String? _errorMessage;
  StreamSubscription<void>? _realtimeSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    _realtimeSub = widget.repository
        .watchGroupChanges(widget.initialGroup.id)
        .listen((_) => _loadData());
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final data = await widget.repository.getGroupDetail(
        widget.initialGroup.id,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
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

  Future<void> _openAddExpense() async {
    final data = _data;
    if (data == null || data.members.isEmpty) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SharedAddExpenseScreen(
          group: data.group,
          members: data.members,
          repository: widget.repository,
        ),
      ),
    );
    if (saved == true) {
      await _loadData();
    }
  }

  Future<void> _showInviteDialog() async {
    final group = _data?.group ?? widget.initialGroup;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gruba Davet Et'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(
                data: group.inviteCode,
                version: QrVersions.auto,
                size: 160,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              group.inviteCode,
              style: Theme.of(dialogContext).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 3),
            ),
            const SizedBox(height: 6),
            const Text(
              'Arkadaşlarınız bu 6 haneli kodu girerek gruba katılabilir.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: group.inviteCode));
              if (!dialogContext.mounted) return;
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('Davet kodu kopyalandı.')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Kopyala'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await SharePlus.instance.share(
                ShareParams(
                  text:
                      'Ortak uygulamasında "${group.name}" grubuna katılmak '
                      'için davet kodu: ${group.inviteCode}',
                ),
              );
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('Paylaş'),
          ),
        ],
      ),
    );
  }

  Future<void> _showExpenseDetail(SharedExpense expense) async {
    final data = _data;
    if (data == null) return;
    final memberMap = {for (final m in data.members) m.id: m};
    final expenseSplits = data.splits
        .where((s) => s.expenseId == expense.id)
        .toList();
    final payerName = memberMap[expense.payerMemberId]?.displayName ?? 'Üye';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      expense.title,
                      style: Theme.of(sheetContext).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    formatCurrency(expense.totalAmount),
                    style: AppTheme.tabularStyle(
                      Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('Kategori: ${expense.category}'),
              Text('Ödeyen: $payerName'),
              Text('Tarih: ${formatDate(expense.date)}'),
              if (expenseSplits.isNotEmpty) ...[
                const Divider(height: 20),
                ...expenseSplits.map(
                  (s) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(memberMap[s.memberId]?.displayName ?? 'Üye'),
                        Text(
                          formatCurrency(s.shareAmount),
                          style: AppTheme.tabularStyle(
                            const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (expense.receiptImageUrl != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final url = await widget.repository.resolveReceiptUrl(
                        expense.receiptImageUrl,
                      );
                      if (!sheetContext.mounted || url == null) return;
                      await ReceiptImageViewer.show(
                        sheetContext,
                        imagePath: url,
                        title: expense.title,
                      );
                    },
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('Fiş Fotoğrafını Gör'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _deleteExpense(SharedExpense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Harcamayı Sil'),
        content: Text('"${expense.title}" kaydını silmek istiyor musunuz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    await widget.repository.deleteExpense(
      groupId: widget.initialGroup.id,
      expenseId: expense.id,
    );
    await _loadData();
    return true;
  }

  Future<void> _showMembersSheet() async {
    final data = _data;
    if (data == null) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _GroupMembersSheet(
        groupId: data.group.id,
        members: data.members,
        repository: widget.repository,
        onChanged: _loadData,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final group = data?.group ?? widget.initialGroup;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(group.name),
          actions: [
            IconButton(
              tooltip: 'Davet kodu ve QR',
              icon: const Icon(Icons.qr_code_rounded),
              onPressed: _showInviteDialog,
            ),
            IconButton(
              tooltip: 'Üyeleri yönet',
              icon: const Icon(Icons.group_outlined),
              onPressed: _showMembersSheet,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Harcamalar'),
              Tab(text: 'Hesaplaşma'),
              Tab(text: 'İstatistik'),
            ],
          ),
        ),
        body: _isLoading
            ? const FintechSkeletonList()
            : _errorMessage != null || data == null
            ? Center(child: Text(_errorMessage ?? 'Veri yüklenemedi.'))
            : TabBarView(
                children: [
                  _buildExpensesTab(data),
                  _buildSettlementTab(data),
                  _buildStatsTab(data),
                ],
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openAddExpense,
          icon: const Icon(Icons.add),
          label: const Text('Harcama Ekle'),
        ),
      ),
    );
  }

  Widget _buildExpensesTab(SharedGroupDetailData data) {
    if (data.expenses.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Henüz harcama yok',
        subtitle: 'İlk harcamayı eklemek için sağ alttaki butonu kullanın.',
      );
    }
    final memberMap = {for (final m in data.members) m.id: m};
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      itemCount: data.expenses.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final expense = data.expenses[index];
        final payerName =
            memberMap[expense.payerMemberId]?.displayName ?? 'Üye';
        final colorScheme = Theme.of(context).colorScheme;
        return Dismissible(
          key: ValueKey('shared-expense-${expense.id}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _deleteExpense(expense),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            decoration: BoxDecoration(
              color: colorScheme.error,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.delete_outline, color: colorScheme.onError),
          ),
          child: Card(
            child: ListTile(
              onTap: () => _showExpenseDetail(expense),
              leading: CircleAvatar(
                backgroundColor: expense.isSettlement
                    ? AppTheme.positiveFor(context).withValues(alpha: 0.14)
                    : colorScheme.primary.withValues(alpha: 0.12),
                foregroundColor: expense.isSettlement
                    ? AppTheme.positiveFor(context)
                    : colorScheme.primary,
                child: Icon(
                  expense.isSettlement
                      ? Icons.handshake_outlined
                      : Icons.receipt_long_outlined,
                ),
              ),
              title: Text(
                expense.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('$payerName • ${formatDate(expense.date)}'),
              trailing: Text(
                formatCurrency(expense.totalAmount),
                style: AppTheme.tabularStyle(
                  TextStyle(
                    fontWeight: FontWeight.bold,
                    color: expense.isSettlement
                        ? AppTheme.positiveFor(context)
                        : colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSettlementTab(SharedGroupDetailData data) {
    final summary = DebtSimplifier.simplifyShared(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        Text(
          'Net Bakiyeler',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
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
                    final bal = summary.netBalancesByMemberId[m.id] ?? 0;
                    final color = bal > 0.005
                        ? AppTheme.positiveFor(context)
                        : bal < -0.005
                        ? AppTheme.negativeFor(context)
                        : Colors.grey;
                    return ListTile(
                      title: Text(m.displayName),
                      trailing: Text(
                        '${bal > 0.005 ? '+' : ''}${formatCurrency(bal)}',
                        style: AppTheme.tabularStyle(
                          TextStyle(color: color, fontWeight: FontWeight.bold),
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
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (summary.transfers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('Tüm hesaplar dengede!', textAlign: TextAlign.center),
            ),
          )
        else
          ...summary.transfers.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: Text(
                    '${t.fromMember.displayName} → ${t.toMember.displayName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Text(
                    formatCurrency(t.amount),
                    style: AppTheme.tabularStyle(
                      TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStatsTab(SharedGroupDetailData data) {
    final legacyMembers = <Member>[];
    final idMap = <String, int>{};
    for (var i = 0; i < data.members.length; i++) {
      idMap[data.members[i].id] = i + 1;
      legacyMembers.add(
        Member(id: i + 1, groupId: 1, name: data.members[i].displayName),
      );
    }
    final legacyExpenses = data.expenses
        .map(
          (e) => Expense(
            groupId: 1,
            payerId: idMap[e.payerMemberId] ?? 0,
            title: e.title,
            totalAmount: e.totalAmount,
            category: e.category,
            date: e.date,
            isSettlement: e.isSettlement,
          ),
        )
        .toList();
    return StatsScreen(members: legacyMembers, expenses: legacyExpenses);
  }
}

class _GroupMembersSheet extends StatefulWidget {
  const _GroupMembersSheet({
    required this.groupId,
    required this.members,
    required this.repository,
    required this.onChanged,
  });

  final String groupId;
  final List<SharedGroupMember> members;
  final OrtakRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<_GroupMembersSheet> createState() => _GroupMembersSheetState();
}

class _GroupMembersSheetState extends State<_GroupMembersSheet> {
  final _guestController = TextEditingController();
  late List<SharedGroupMember> _members;

  @override
  void initState() {
    super.initState();
    _members = List.of(widget.members);
  }

  @override
  void dispose() {
    _guestController.dispose();
    super.dispose();
  }

  Future<void> _addGuest() async {
    final name = _guestController.text.trim();
    if (name.isEmpty) return;
    await widget.repository.addGroupMember(
      groupId: widget.groupId,
      draft: GroupMemberDraft(displayName: name, isGuest: true),
    );
    _guestController.clear();
    final updated = await widget.repository.getGroupDetail(widget.groupId);
    await widget.onChanged();
    if (!mounted) return;
    setState(() => _members = updated.members);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Grup Üyeleri (${_members.length})',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _guestController,
                  decoration: const InputDecoration(
                    labelText: 'Misafir üye adı',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _addGuest(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _addGuest, child: const Text('Ekle')),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _members.length,
              itemBuilder: (context, index) {
                final m = _members[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.displayName),
                  subtitle: m.isGuest ? const Text('Misafir üye') : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
