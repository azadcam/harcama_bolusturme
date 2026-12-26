import 'package:material_ui/material_ui.dart';

import '../data/ortak_repository.dart';
import '../models/expense.dart';
import '../models/recurring_expense.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/member_display_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';

class RecurringExpensesScreen extends StatefulWidget {
  const RecurringExpensesScreen({
    super.key,
    required this.group,
    required this.repository,
  });

  final SharedGroup group;
  final OrtakRepository repository;

  @override
  State<RecurringExpensesScreen> createState() =>
      _RecurringExpensesScreenState();
}

class _RecurringExpensesScreenState extends State<RecurringExpensesScreen> {
  SharedGroupDetailData? _data;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final data = await widget.repository.getGroupDetail(widget.group.id);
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

  Future<void> _toggleActive(RecurringExpense template, bool isActive) async {
    try {
      await widget.repository.setRecurringExpenseActive(
        groupId: widget.group.id,
        recurringId: template.id,
        isActive: isActive,
      );
      await _loadData();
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

  Future<void> _openForm({RecurringExpense? editing}) async {
    final data = _data;
    if (data == null) return;
    final activeMembers = data.members.where((m) => m.isActive).toList();
    if (activeMembers.isEmpty) return;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _RecurringExpenseFormSheet(
        group: data.group,
        members: activeMembers,
        repository: widget.repository,
        editing: editing,
      ),
    );
    if (saved == true) {
      await widget.repository.generateDueRecurringExpenses(widget.group.id);
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final memberLabels = data == null
        ? const <String, String>{}
        : MemberDisplayHelper.buildLabels(
            members: data.members,
            currentUserId: widget.repository.currentUserId,
            profiles: data.memberProfiles,
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Tekrarlayan Giderler')),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null || data == null
          ? OrtakErrorView(
              message: _errorMessage ?? 'Veri yüklenemedi.',
              onRetry: () {
                setState(() => _isLoading = true);
                _loadData();
              },
            )
          : data.recurringExpenses.isEmpty
          ? const FintechEmptyState(
              icon: Icons.autorenew_rounded,
              title: 'Tekrarlayan gider yok',
              subtitle: 'Kira, aidat veya internet gibi düzenli harcamalar için şablon ekleyin.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: data.recurringExpenses.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = data.recurringExpenses[index];
                final payerName = memberLabels[item.payerMemberId] ?? 'Üye';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Text(
                              formatCurrency(item.totalAmount),
                              style: AppTheme.tabularStyle(
                                TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.scheduleLabel} • ${item.category} • Ödeyen: $payerName',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Switch(
                              value: item.isActive,
                              onChanged: (value) => _toggleActive(item, value),
                            ),
                            Text(item.isActive ? 'Aktif' : 'Duraklatıldı'),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () => _openForm(editing: item),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Düzenle'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Şablon Ekle'),
      ),
    );
  }
}

class _RecurringExpenseFormSheet extends StatefulWidget {
  const _RecurringExpenseFormSheet({
    required this.group,
    required this.members,
    required this.repository,
    this.editing,
  });

  final SharedGroup group;
  final List<SharedGroupMember> members;
  final OrtakRepository repository;
  final RecurringExpense? editing;

  @override
  State<_RecurringExpenseFormSheet> createState() =>
      _RecurringExpenseFormSheetState();
}

class _RecurringExpenseFormSheetState
    extends State<_RecurringExpenseFormSheet> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _dayController = TextEditingController();

  late String _category;
  late RecurringFrequency _frequency;
  late String _payerMemberId;
  late Set<String> _selectedMemberIds;
  late DateTime _startDate;
  bool _isSaving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _titleController.text = editing.title;
      _amountController.text = editing.totalAmount
          .toStringAsFixed(2)
          .replaceAll('.', ',');
      _dayController.text = editing.dayOfPeriod.toString();
      _category = ExpenseCategories.all.contains(editing.category)
          ? editing.category
          : 'Fatura';
      _frequency = editing.frequency;
      _payerMemberId = editing.payerMemberId;
      _selectedMemberIds = editing.splitConfig.map((c) => c.memberId).toSet();
      _startDate = editing.startDate;
    } else {
      _dayController.text = '1';
      _category = 'Fatura';
      _frequency = RecurringFrequency.monthly;
      final uid = widget.repository.currentUserId;
      final me = widget.members.where((m) => m.userId == uid).firstOrNull;
      _payerMemberId = me?.id ?? widget.members.first.id;
      _selectedMemberIds = widget.members.map((m) => m.id).toSet();
      _startDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final amount = parseAmount(_amountController.text);
    final rawDay = int.tryParse(_dayController.text.trim());
    final maxDay = _frequency == RecurringFrequency.monthly ? 31 : 7;

    if (title.isEmpty) {
      _showError('Lütfen bir başlık girin.');
      return;
    }
    if (amount == null || DebtSimplifier.toKurus(amount) <= 0) {
      _showError('Geçerli bir tutar girin.');
      return;
    }
    if (rawDay == null || rawDay < 1 || rawDay > maxDay) {
      _showError('Gün değeri 1 ile $maxDay arasında olmalıdır.');
      return;
    }
    if (_selectedMemberIds.isEmpty) {
      _showError('En az bir katılımcı seçin.');
      return;
    }

    final splitConfig = _selectedMemberIds
        .map((id) => RecurringSplitConfigItem(memberId: id))
        .toList();

    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        await widget.repository.updateRecurringExpense(
          groupId: widget.group.id,
          recurringId: widget.editing!.id,
          payerMemberId: _payerMemberId,
          title: title,
          totalAmount: DebtSimplifier.fromKurus(DebtSimplifier.toKurus(amount)),
          category: _category,
          frequency: _frequency,
          dayOfPeriod: rawDay,
          splitType: SplitType.equal,
          splitConfig: splitConfig,
          startDate: _startDate,
        );
      } else {
        await widget.repository.createRecurringExpense(
          groupId: widget.group.id,
          payerMemberId: _payerMemberId,
          title: title,
          totalAmount: DebtSimplifier.fromKurus(DebtSimplifier.toKurus(amount)),
          category: _category,
          frequency: _frequency,
          dayOfPeriod: rawDay,
          splitType: SplitType.equal,
          splitConfig: splitConfig,
          startDate: _startDate,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: widget.members,
      currentUserId: widget.repository.currentUserId,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: widget.members,
      paletteLength: context.appColors.avatarPalette.length,
    );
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
              _isEditing
                  ? 'Tekrarlayan Gideri Düzenle'
                  : 'Yeni Tekrarlayan Gider',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            if (_isEditing) ...[
              const SizedBox(height: 4),
              Text(
                'Değişiklikler yalnızca gelecek dönemleri etkiler; geçmiş harcamalar korunur.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Başlık (örn. Ev Kirası)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Tutar (₺)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<RecurringFrequency>(
                    initialValue: _frequency,
                    decoration: const InputDecoration(labelText: 'Sıklık'),
                    items: RecurringFrequency.values
                        .map(
                          (f) =>
                              DropdownMenuItem(value: f, child: Text(f.label)),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _frequency = value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _dayController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _frequency == RecurringFrequency.monthly
                          ? 'Ayın günü (1-31)'
                          : 'Haftanın günü (1-7)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _payerMemberId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ödeyen'),
              items: widget.members
                  .map(
                    (m) => DropdownMenuItem(
                      value: m.id,
                      child: Row(
                        children: [
                          MemberAvatar(
                            name: m.displayName,
                            colorIndex: colorIndices[m.id] ?? 0,
                            radius: 10,
                            fontSize: 9,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              memberLabels[m.id] ?? m.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _payerMemberId = value);
                }
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: widget.members.map((m) {
                return FilterChip(
                  avatar: MemberAvatar(
                    name: m.displayName,
                    colorIndex: colorIndices[m.id] ?? 0,
                    radius: 11,
                    fontSize: 9,
                  ),
                  label: Text(memberLabels[m.id] ?? m.displayName),
                  selected: _selectedMemberIds.contains(m.id),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedMemberIds.add(m.id);
                      } else {
                        _selectedMemberIds.remove(m.id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(_isEditing ? 'Güncelle' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
