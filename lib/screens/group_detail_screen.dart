import 'package:material_ui/material_ui.dart';

import '../data/database_helper.dart';
import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/group.dart';
import '../models/member.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../widgets/receipt_image_viewer.dart';
import '../widgets/settlement_view.dart';
import 'add_expense_screen.dart';
import 'stats_screen.dart';

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({
    super.key,
    required this.group,
    required this.databaseHelper,
  });

  final Group group;
  final DatabaseHelper databaseHelper;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  List<Member> _members = const [];
  List<Expense> _expenses = const [];
  List<ExpenseSplit> _splits = const [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final groupId = widget.group.id!;
    final members = await widget.databaseHelper.getMembersByGroup(groupId);
    final expenses = await widget.databaseHelper.getExpensesByGroup(groupId);
    final splits = await widget.databaseHelper.getSplitsByGroup(groupId);

    if (!mounted) return;
    setState(() {
      _members = members;
      _expenses = expenses;
      _splits = splits;
      _isLoading = false;
    });
  }

  Map<int, Member> get _memberMap => {
    for (final member in _members)
      if (member.id != null) member.id!: member,
  };

  Future<void> _openAddExpense() async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Harcama eklemek için önce en az bir üye ekleyin.'),
        ),
      );
      return;
    }

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddExpenseScreen(
          group: widget.group,
          members: _members,
          databaseHelper: widget.databaseHelper,
        ),
      ),
    );

    if (saved == true) {
      await _loadData();
    }
  }

  Future<bool> _confirmAndDeleteExpense(Expense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Harcamayı Sil'),
        content: Text(
          '"${expense.title}" kaydını silmek istediğinize emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;

    await widget.databaseHelper.deleteExpense(expense.id!);
    if (!mounted) return true;
    await _loadData();
    if (!mounted) return true;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Harcama silindi.')));
    return true;
  }

  Future<void> _showExpenseDetail(Expense expense) async {
    final memberMap = _memberMap;
    final splits = _splits.where((s) => s.expenseId == expense.id).toList();
    final payerName = memberMap[expense.payerId]?.name ?? 'Bilinmiyor';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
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
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    formatCurrency(expense.totalAmount),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Kategori: ${expense.category}'),
              const SizedBox(height: 4),
              Text('Ödeyen: $payerName'),
              const SizedBox(height: 4),
              Text('Tarih: ${formatDate(expense.date)}'),
              if (splits.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Paylar', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                ...splits.map((split) {
                  final name = memberMap[split.memberId]?.name ?? 'Bilinmiyor';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(name),
                        Text(
                          formatCurrency(split.shareAmount),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              if (expense.receiptImagePath != null) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ReceiptImageViewer.show(
                        context,
                        imagePath: expense.receiptImagePath!,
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

  Future<void> _showMembersSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _MembersSheet(
        groupId: widget.group.id!,
        databaseHelper: widget.databaseHelper,
        initialMembers: _members,
        onChanged: _loadData,
      ),
    );
  }

  Future<void> _handleSettle(DebtTransfer transfer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ödemeyi Onayla'),
        content: Text(
          '${transfer.fromMember.name} kişisinin ${transfer.toMember.name} '
          'kişisine ${formatCurrency(transfer.amount)} ödemesini kaydetmek '
          'istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Onayla'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await widget.databaseHelper.insertSettlement(
      groupId: widget.group.id!,
      fromMemberId: transfer.fromMember.id!,
      toMemberId: transfer.toMember.id!,
      amount: transfer.amount,
    );
    if (!mounted) return;
    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ödeme kaydedildi.')));
  }

  IconData _categoryIcon(String category, bool isSettlement) {
    if (isSettlement) return Icons.handshake_outlined;
    return switch (category) {
      'Market' => Icons.shopping_cart_outlined,
      'Fatura' => Icons.receipt_outlined,
      'Yemek' => Icons.restaurant_outlined,
      'Ulaşım' => Icons.directions_car_outlined,
      _ => Icons.category_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final memberMap = _memberMap;
    final debtSummary = DebtSimplifier.simplify(
      members: _members,
      expenses: _expenses,
      splits: _splits,
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.group.name),
          actions: [
            IconButton(
              icon: const Icon(Icons.group_outlined),
              tooltip: 'Üyeleri yönet',
              onPressed: _showMembersSheet,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Harcamalar', icon: Icon(Icons.receipt_long_outlined)),
              Tab(text: 'Hesaplaşma', icon: Icon(Icons.swap_horiz_rounded)),
              Tab(text: 'İstatistik', icon: Icon(Icons.pie_chart_outline)),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildExpensesTab(memberMap),
                  SettlementView(summary: debtSummary, onSettle: _handleSettle),
                  StatsScreen(members: _members, expenses: _expenses),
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

  Widget _buildExpensesTab(Map<int, Member> memberMap) {
    if (_expenses.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.receipt_long_outlined, size: 56),
              SizedBox(height: 12),
              Text(
                'Henüz harcama eklenmedi.',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 4),
              Text(
                'Yeni harcama eklemek için sağ alttaki butonu kullanın.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
      itemCount: _expenses.length,
      itemBuilder: (context, index) {
        final expense = _expenses[index];
        final payerName = memberMap[expense.payerId]?.name ?? 'Bilinmiyor';
        final colorScheme = Theme.of(context).colorScheme;

        return Dismissible(
          key: ValueKey('expense-${expense.id}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _confirmAndDeleteExpense(expense),
          background: Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: colorScheme.error,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            child: Icon(Icons.delete_outline, color: colorScheme.onError),
          ),
          child: Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => _showExpenseDetail(expense),
              leading: CircleAvatar(
                backgroundColor: expense.isSettlement
                    ? Colors.green.withValues(alpha: 0.14)
                    : colorScheme.secondaryContainer,
                foregroundColor: expense.isSettlement
                    ? Colors.green.shade800
                    : colorScheme.onSecondaryContainer,
                child: Icon(
                  _categoryIcon(expense.category, expense.isSettlement),
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      expense.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (expense.receiptImagePath != null)
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(Icons.attach_file_rounded, size: 16),
                    ),
                ],
              ),
              subtitle: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('$payerName • ${formatDate(expense.date)}'),
                  if (expense.isSettlement)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Mahsuplaşma',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              trailing: Text(
                formatCurrency(expense.totalAmount),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: expense.isSettlement
                      ? Colors.green.shade700
                      : colorScheme.primary,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MembersSheet extends StatefulWidget {
  const _MembersSheet({
    required this.groupId,
    required this.databaseHelper,
    required this.initialMembers,
    required this.onChanged,
  });

  final int groupId;
  final DatabaseHelper databaseHelper;
  final List<Member> initialMembers;
  final Future<void> Function() onChanged;

  @override
  State<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends State<_MembersSheet> {
  final _nameController = TextEditingController();
  late List<Member> _members;

  @override
  void initState() {
    super.initState();
    _members = List<Member>.of(widget.initialMembers);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final updated = await widget.databaseHelper.getMembersByGroup(
      widget.groupId,
    );
    await widget.onChanged();
    if (!mounted) return;
    setState(() => _members = updated);
  }

  Future<void> _addMember() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    await widget.databaseHelper.insertMember(
      Member(groupId: widget.groupId, name: name),
    );
    _nameController.clear();
    await _refresh();
  }

  Future<void> _removeMember(Member member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Üyeyi Sil'),
        content: Text(
          '${member.name} silinirse bu üyeye bağlı harcamalar ve paylar da silinecektir. Devam etmek istiyor musunuz?',
        ),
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
    if (confirmed != true) return;
    await widget.databaseHelper.deleteMember(member.id!);
    await _refresh();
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
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Yeni üye adı',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _addMember(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _addMember,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Ekle'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_members.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Bu grupta henüz üye yok.'),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _members.length,
                itemBuilder: (context, index) {
                  final member = _members[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Text(
                        member.name.isNotEmpty
                            ? member.name[0].toUpperCase()
                            : '?',
                      ),
                    ),
                    title: Text(member.name),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Üyeyi sil',
                      onPressed: () => _removeMember(member),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
