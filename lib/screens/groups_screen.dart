import 'package:material_ui/material_ui.dart';

import '../data/database_helper.dart';
import '../models/group.dart';
import '../models/member.dart';
import '../services/formatters.dart';
import 'group_detail_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, this.databaseHelper});

  final DatabaseHelper? databaseHelper;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  late final DatabaseHelper _db;
  List<_GroupSummaryItem> _items = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _db = widget.databaseHelper ?? DatabaseHelper.instance;
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    try {
      final groups = await _db.getGroups();
      final items = <_GroupSummaryItem>[];

      for (final group in groups) {
        final groupId = group.id!;
        final members = await _db.getMembersByGroup(groupId);
        final expenses = await _db.getExpensesByGroup(groupId);
        final totalExpense = expenses
            .where((e) => !e.isSettlement)
            .fold<double>(0, (sum, e) => sum + e.totalAmount);
        items.add(
          _GroupSummaryItem(
            group: group,
            memberCount: members.length,
            totalExpense: totalExpense,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Veriler yüklenirken hata oluştu:\n$error';
      });
    }
  }

  Future<void> _showCreateGroupDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateGroupDialog(databaseHelper: _db),
    );

    if (created == true) {
      await _loadGroups();
    }
  }

  Future<void> _confirmDeleteGroup(Group group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Grubu Sil'),
        content: Text(
          '"${group.name}" grubu ve tüm harcama geçmişi silinecek. Emin misiniz?',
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

    await _db.deleteGroup(group.id!);
    if (!mounted) return;
    await _loadGroups();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('"${group.name}" grubu silindi.')));
  }

  Future<void> _openGroup(Group group) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupDetailScreen(group: group, databaseHelper: _db),
      ),
    );
    await _loadGroups();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Harcama Bölüştürme')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 56,
                      color: colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    SelectableText(_errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() {
                          _isLoading = true;
                          _errorMessage = null;
                        });
                        _loadGroups();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Tekrar Dene'),
                    ),
                  ],
                ),
              ),
            )
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      size: 72,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Henüz grup yok',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Arkadaşlarınızla veya ev arkadaşlarınızla harcamaları '
                      'kolayca bölüştürmek için ilk grubunuzu oluşturun.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _showCreateGroupDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('Yeni Grup Oluştur'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    onTap: () => _openGroup(item.group),
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: const Icon(Icons.groups_rounded),
                    ),
                    title: Text(
                      item.group.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${item.memberCount} üye • ${formatCurrency(item.totalExpense)}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Grubu sil',
                      onPressed: () => _confirmDeleteGroup(item.group),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        icon: const Icon(Icons.add),
        label: const Text('Yeni Grup'),
      ),
    );
  }
}

class _GroupSummaryItem {
  const _GroupSummaryItem({
    required this.group,
    required this.memberCount,
    required this.totalExpense,
  });

  final Group group;
  final int memberCount;
  final double totalExpense;
}

class _CreateGroupDialog extends StatefulWidget {
  const _CreateGroupDialog({required this.databaseHelper});

  final DatabaseHelper databaseHelper;

  @override
  State<_CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<_CreateGroupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _membersController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _membersController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      final groupId = await widget.databaseHelper.insertGroup(
        Group(name: _nameController.text.trim(), createdAt: DateTime.now()),
      );

      final rawMembers = _membersController.text
          .split(',')
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty);
      for (final memberName in rawMembers) {
        await widget.databaseHelper.insertMember(
          Member(groupId: groupId, name: memberName),
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni Grup Oluştur'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Grup Adı',
                  hintText: 'Örn. Ev Arkadaşları',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen grup adı girin.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _membersController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Üyeler (virgülle ayırın)',
                  hintText: 'Örn. Ali, Ayşe, Mehmet',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: const Text('Oluştur'),
        ),
      ],
    );
  }
}
