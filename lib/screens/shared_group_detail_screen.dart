import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/expense.dart';
import '../models/guest_claim_request.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/expense_filter.dart';
import '../services/formatters.dart';
import '../services/member_display_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';
import '../widgets/payment_details_section.dart';
import '../widgets/receipt_image_viewer.dart';
import '../widgets/shared_settlement_view.dart';
import '../widgets/status_badge.dart';
import 'add_person_screen.dart';
import 'recurring_expenses_screen.dart';
import 'shared_add_expense_screen.dart';
import 'shared_stats_screen.dart';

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
  bool _hasGeneratedRecurring = false;
  String? _errorMessage;
  StreamSubscription<void>? _realtimeSub;
  final _searchController = TextEditingController();
  final _minAmountController = TextEditingController();
  final _maxAmountController = TextEditingController();
  ExpenseFilterCriteria _filterCriteria = ExpenseFilterCriteria.empty;
  bool _isFilterExpanded = false;

  @override
  void initState() {
    super.initState();
    _initLoad();
    _realtimeSub = widget.repository
        .watchGroupChanges(widget.initialGroup.id)
        .listen((_) => _loadData());
  }

  Future<void> _initLoad() async {
    if (!_hasGeneratedRecurring) {
      _hasGeneratedRecurring = true;
      try {
        await widget.repository.generateDueRecurringExpenses(
          widget.initialGroup.id,
        );
      } catch (_) {
        // Eksik dönem kontrolü başarısız olursa grup ekranının açılmasını engelleme.
      }
    }
    await _loadData();
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _searchController.dispose();
    _minAmountController.dispose();
    _maxAmountController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchController.clear();
    _minAmountController.clear();
    _maxAmountController.clear();
    setState(() {
      _filterCriteria = ExpenseFilterCriteria.empty;
    });
  }

  void _applyAmountInputs() {
    final minParsed = parseAmount(_minAmountController.text);
    final maxParsed = parseAmount(_maxAmountController.text);
    final minKurus = (minParsed != null && minParsed >= 0)
        ? DebtSimplifier.toKurus(minParsed)
        : null;
    final maxKurus = (maxParsed != null && maxParsed >= 0)
        ? DebtSimplifier.toKurus(maxParsed)
        : null;
    setState(() {
      _filterCriteria = _filterCriteria.copyWith(
        minAmountKurus: minKurus,
        clearMinAmount: minKurus == null,
        maxAmountKurus: maxKurus,
        clearMaxAmount: maxKurus == null,
      );
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final initialRange =
        (_filterCriteria.startDate != null && _filterCriteria.endDate != null)
        ? DateTimeRange(
            start: _filterCriteria.startDate!,
            end: _filterCriteria.endDate!,
          )
        : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
      helpText: AppStrings.filterDateRangeLabel,
      cancelText: AppStrings.cancel,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _filterCriteria = _filterCriteria.copyWith(
        startDate: picked.start,
        endDate: picked.end,
      );
    });
  }

  void _applyDatePreset(DateTime start, DateTime end) {
    setState(() {
      _filterCriteria = _filterCriteria.copyWith(
        startDate: start,
        endDate: end,
      );
    });
  }

  String _formatDateRangeLabel(DateTime? start, DateTime? end) {
    if (start != null && end != null) {
      return '${formatDate(start)} – ${formatDate(end)}';
    }
    if (start != null) return '${formatDate(start)}+';
    if (end != null) return '≤ ${formatDate(end)}';
    return AppStrings.filterSelectDateRange;
  }

  String _formatAmountRangeLabel(int? minKurus, int? maxKurus) {
    if (minKurus != null && maxKurus != null) {
      return '${formatCurrency(DebtSimplifier.fromKurus(minKurus))} – '
          '${formatCurrency(DebtSimplifier.fromKurus(maxKurus))}';
    }
    if (minKurus != null) {
      return '≥ ${formatCurrency(DebtSimplifier.fromKurus(minKurus))}';
    }
    if (maxKurus != null) {
      return '≤ ${formatCurrency(DebtSimplifier.fromKurus(maxKurus))}';
    }
    return AppStrings.filterAmountRangeLabel;
  }

  List<Widget> _buildFilterControls(
    SharedGroupDetailData data,
    Map<String, String> memberLabels,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final activeCount = _filterCriteria.activeFilterCount;
    final categories = <String>{
      ...ExpenseCategories.all,
      ...data.expenses.map((e) => e.category),
    }.toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return [
      TextField(
        key: const ValueKey('expense-search-field'),
        controller: _searchController,
        decoration: InputDecoration(
          hintText: AppStrings.expenseSearchHint,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _filterCriteria.hasQuery
              ? IconButton(
                  tooltip: 'Aramayı temizle',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _filterCriteria = _filterCriteria.copyWith(query: '');
                    });
                  },
                  icon: const Icon(Icons.close_rounded),
                )
              : null,
        ),
        onChanged: (value) {
          setState(() {
            _filterCriteria = _filterCriteria.copyWith(query: value);
          });
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _isFilterExpanded
              ? FilledButton.tonalIcon(
                  key: const ValueKey('toggle-filter-panel'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () =>
                      setState(() => _isFilterExpanded = !_isFilterExpanded),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    activeCount > 0
                        ? '${AppStrings.filterButtonLabel} ($activeCount)'
                        : AppStrings.filterButtonLabel,
                  ),
                )
              : OutlinedButton.icon(
                  key: const ValueKey('toggle-filter-panel'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () =>
                      setState(() => _isFilterExpanded = !_isFilterExpanded),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    activeCount > 0
                        ? '${AppStrings.filterButtonLabel} ($activeCount)'
                        : AppStrings.filterButtonLabel,
                  ),
                ),
          if (_filterCriteria.hasActiveFilters) ...[
            Semantics(
              container: true,
              label: AppStrings.activeFiltersCount(activeCount),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: AppRadii.pillBorder,
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.filter_alt_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      AppStrings.activeFiltersCount(activeCount),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('clear-filters-button'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _clearFilters,
              icon: const Icon(Icons.filter_list_off_rounded, size: 18),
              label: const Text(AppStrings.clearFilters),
            ),
          ],
          if (_filterCriteria.hasMember)
            InputChip(
              label: Text(memberLabels[_filterCriteria.memberId] ?? 'Üye'),
              onDeleted: () => setState(() {
                _filterCriteria = _filterCriteria.copyWith(clearMember: true);
              }),
            ),
          if (_filterCriteria.hasCategory)
            InputChip(
              label: Text(_filterCriteria.category!),
              onDeleted: () => setState(() {
                _filterCriteria = _filterCriteria.copyWith(clearCategory: true);
              }),
            ),
          if (_filterCriteria.hasDateRange)
            InputChip(
              label: Text(
                _formatDateRangeLabel(
                  _filterCriteria.startDate,
                  _filterCriteria.endDate,
                ),
              ),
              onDeleted: () => setState(() {
                _filterCriteria = _filterCriteria.copyWith(
                  clearDateRange: true,
                );
              }),
            ),
          if (_filterCriteria.hasAmountRange)
            InputChip(
              label: Text(
                _formatAmountRangeLabel(
                  _filterCriteria.minAmountKurus,
                  _filterCriteria.maxAmountKurus,
                ),
              ),
              onDeleted: () {
                _minAmountController.clear();
                _maxAmountController.clear();
                setState(() {
                  _filterCriteria = _filterCriteria.copyWith(
                    clearAmountRange: true,
                  );
                });
              },
            ),
        ],
      ),
      if (_isFilterExpanded) ...[
        const SizedBox(height: AppSpacing.sm),
        Card(
          key: const ValueKey('expense-filter-panel'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.filterPersonLabel,
                  style: AppTypography.sectionTitle(context),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    ChoiceChip(
                      label: const Text(AppStrings.filterAllOption),
                      selected: !_filterCriteria.hasMember,
                      onSelected: (_) => setState(() {
                        _filterCriteria = _filterCriteria.copyWith(
                          clearMember: true,
                        );
                      }),
                    ),
                    ...data.members.map((m) {
                      final selected = _filterCriteria.memberId == m.id;
                      return ChoiceChip(
                        label: Text(memberLabels[m.id] ?? m.displayName),
                        selected: selected,
                        onSelected: (isSelected) => setState(() {
                          _filterCriteria = isSelected
                              ? _filterCriteria.copyWith(memberId: m.id)
                              : _filterCriteria.copyWith(clearMember: true);
                        }),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppStrings.filterCategoryLabel,
                  style: AppTypography.sectionTitle(context),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    ChoiceChip(
                      label: const Text(AppStrings.filterAllOption),
                      selected: !_filterCriteria.hasCategory,
                      onSelected: (_) => setState(() {
                        _filterCriteria = _filterCriteria.copyWith(
                          clearCategory: true,
                        );
                      }),
                    ),
                    ...categories.map((cat) {
                      final selected = _filterCriteria.category == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: selected,
                        onSelected: (isSelected) => setState(() {
                          _filterCriteria = isSelected
                              ? _filterCriteria.copyWith(category: cat)
                              : _filterCriteria.copyWith(clearCategory: true);
                        }),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppStrings.filterDateRangeLabel,
                  style: AppTypography.sectionTitle(context),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _pickDateRange,
                      icon: const Icon(Icons.date_range_outlined, size: 18),
                      label: Text(
                        _formatDateRangeLabel(
                          _filterCriteria.startDate,
                          _filterCriteria.endDate,
                        ),
                      ),
                    ),
                    ActionChip(
                      label: const Text(AppStrings.filterPresetLast7Days),
                      onPressed: () => _applyDatePreset(
                        today.subtract(const Duration(days: 6)),
                        today,
                      ),
                    ),
                    ActionChip(
                      label: const Text(AppStrings.filterPresetLast30Days),
                      onPressed: () => _applyDatePreset(
                        today.subtract(const Duration(days: 29)),
                        today,
                      ),
                    ),
                    ActionChip(
                      label: const Text(AppStrings.filterPresetThisMonth),
                      onPressed: () => _applyDatePreset(
                        DateTime(today.year, today.month, 1),
                        today,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppStrings.filterAmountRangeLabel,
                  style: AppTypography.sectionTitle(context),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('filter-min-amount'),
                        controller: _minAmountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTypography.tabular(
                          theme.textTheme.bodyMedium,
                        ),
                        decoration: const InputDecoration(
                          labelText: AppStrings.filterMinAmountHint,
                          isDense: true,
                        ),
                        onChanged: (_) => _applyAmountInputs(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('filter-max-amount'),
                        controller: _maxAmountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTypography.tabular(
                          theme.textTheme.bodyMedium,
                        ),
                        decoration: const InputDecoration(
                          labelText: AppStrings.filterMaxAmountHint,
                          isDense: true,
                        ),
                        onChanged: (_) => _applyAmountInputs(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
    ];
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
    if (data == null || data.members.where((m) => m.isActive).isEmpty) return;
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
      builder: (_) => _InviteCodeDialog(
        group: group,
        repository: widget.repository,
        onRegenerated: _loadData,
      ),
    );
  }

  Future<void> _openEditExpense(SharedExpense expense) async {
    final data = _data;
    if (data == null) return;
    final expenseSplits = data.splits
        .where((s) => s.expenseId == expense.id)
        .toList();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SharedAddExpenseScreen(
          group: data.group,
          members: data.members,
          repository: widget.repository,
          editingExpense: expense,
          existingSplits: expenseSplits,
        ),
      ),
    );
    if (saved == true) {
      await _loadData();
    }
  }

  Future<void> _showExpenseDetail(SharedExpense expense) async {
    final data = _data;
    if (data == null) return;
    final memberMap = {for (final m in data.members) m.id: m};
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: widget.repository.currentUserId,
      profiles: data.memberProfiles,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: data.members,
      paletteLength: context.appColors.avatarPalette.length,
    );
    final expenseSplits = data.splits
        .where((s) => s.expenseId == expense.id)
        .toList();
    final history = data.historyForExpense(expense.id);
    final historyTimestamp = DateFormat('dd.MM.yyyy HH:mm');
    final payerName = memberLabels[expense.payerMemberId] ?? 'Üye';
    final canManage = data.canManageExpense(
      expense,
      widget.repository.currentUserId,
    );
    final canCancelSettlement = data.canCancelSettlement(
      expense,
      widget.repository.currentUserId,
    );

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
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
                        color: AppTheme.neutralFor(sheetContext),
                      ),
                    ),
                  ),
                ],
              ),
              if (data.isExpenseEdited(expense)) ...[
                const SizedBox(height: AppSpacing.sm),
                OrtakStatusBadge.edited(compact: true),
              ],
              const SizedBox(height: 10),
              Text('Kategori: ${expense.category}'),
              Text('Ödeyen: $payerName'),
              Text('Tarih: ${formatDate(expense.date)}'),
              if (expense.isSettlement) ...[
                const SizedBox(height: AppSpacing.sm),
                PaymentDetailsSection(
                  paymentMethod: expense.paymentMethod,
                  paymentNote: expense.paymentNote,
                  paymentReceiptPath: expense.paymentReceiptPath,
                  repository: widget.repository,
                ),
              ],
              if (expenseSplits.isNotEmpty) ...[
                const Divider(height: 20),
                ...expenseSplits.map(
                  (s) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        MemberAvatar(
                          name: memberMap[s.memberId]?.displayName ?? 'Üye',
                          colorIndex: colorIndices[s.memberId] ?? 0,
                          radius: 10,
                          fontSize: 9,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(memberLabels[s.memberId] ?? 'Üye'),
                        ),
                        Text(
                          formatCurrency(s.shareAmount),
                          style: AppTheme.tabularStyle(
                            TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.neutralFor(sheetContext),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (history.isNotEmpty) ...[
                const Divider(height: 24),
                Text(
                  'Değişiklik Geçmişi',
                  style: Theme.of(sheetContext).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...history.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(sheetContext)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.changerName} • ${historyTimestamp.format(entry.changedAt)}',
                            style: Theme.of(sheetContext).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(sheetContext)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${entry.fieldLabel}: '
                            '${entry.formatValue(entry.oldValue)} → '
                            '${entry.formatValue(entry.newValue)}',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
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
              if (canManage && !expense.isSettlement) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await _openEditExpense(expense);
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Harcamayı Düzenle'),
                  ),
                ),
              ],
              if (canManage) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(sheetContext).colorScheme.error,
                    ),
                    onPressed: () async {
                      final cancelled = await _deleteExpense(expense);
                      if (cancelled && sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Harcamayı İptal Et'),
                  ),
                ),
              ],
              if (canCancelSettlement) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: Theme.of(sheetContext).colorScheme.error,
                    ),
                    onPressed: () async {
                      final cancelled = await _cancelSettlement(expense);
                      if (cancelled && sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text(AppStrings.cancelSettlement),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _cancelSettlement(SharedExpense settlement) async {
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
    if (confirmed != true) return false;
    try {
      await widget.repository.cancelSettlement(
        groupId: widget.initialGroup.id,
        expenseId: settlement.id,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.settlementCancelled)),
        );
      }
      return true;
    } on OrtakException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return false;
    }
  }

  Future<bool> _deleteExpense(SharedExpense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Harcamayı İptal Et'),
        content: Text(
          '"${expense.title}" kaydını iptal etmek istiyor musunuz? '
          'İptal edilen harcama bakiyelerden düşülür.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('İptal Et'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await widget.repository.deleteExpense(
        groupId: widget.initialGroup.id,
        expenseId: expense.id,
      );
      await _loadData();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            content: const Text(AppStrings.expenseDeletedMessage),
            action: SnackBarAction(
              label: AppStrings.undoAction,
              onPressed: () => _restoreExpense(expense.id),
            ),
          ),
        );
      }
      return true;
    } on OrtakException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return false;
    }
  }

  Future<void> _restoreExpense(String expenseId) async {
    try {
      await widget.repository.restoreExpense(
        groupId: widget.initialGroup.id,
        expenseId: expenseId,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.expenseRestoredMessage)),
        );
      }
    } on OrtakException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _showMembersSheet() async {
    final data = _data;
    if (data == null) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _GroupMembersSheet(
        data: data,
        repository: widget.repository,
        onChanged: _loadData,
      ),
    );
  }

  Future<void> _toggleArchive() async {
    final data = _data;
    if (data == null) return;
    final archiving = !data.group.isArchived;
    final summary = DebtSimplifier.simplify(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
    );
    final hasOpenDebt = summary.transfers.isNotEmpty;

    final message = archiving
        ? (hasOpenDebt
              ? 'Bu grupta hâlâ açık borçlar var. Yine de grubu arşivlemek istiyor musunuz?'
              : 'Grubu silmeden arşive taşımak istiyor musunuz?')
        : 'Grubu yeniden aktif gruplara taşımak istiyor musunuz?';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(archiving ? 'Grubu Arşivle' : 'Arşivden Çıkar'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(archiving ? 'Arşivle' : 'Aktifleştir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.setGroupArchived(
        groupId: data.group.id,
        isArchived: archiving,
      );
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            archiving ? 'Grup arşivlendi.' : 'Grup aktifleştirildi.',
          ),
        ),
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

  Future<void> _showTransferOwnershipDialog() async {
    final data = _data;
    if (data == null) return;
    final currentUid = widget.repository.currentUserId;
    final candidates = data.members
        .where(
          (m) =>
              m.isActive &&
              !m.isGuest &&
              m.userId != null &&
              m.userId != currentUid,
        )
        .toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Kuruculuk devredilebilecek başka aktif ve kayıtlı üye bulunmuyor.',
          ),
        ),
      );
      return;
    }

    final memberLabels = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: currentUid,
      profiles: data.memberProfiles,
    );
    final selected = await showDialog<SharedGroupMember>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Kuruculuğu Devret'),
        children: candidates
            .map(
              (m) => SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(m),
                child: Text(memberLabels[m.id] ?? m.displayName),
              ),
            )
            .toList(),
      ),
    );
    if (selected == null || selected.userId == null || !mounted) return;
    final selectedLabel = memberLabels[selected.id] ?? selected.displayName;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kuruculuk Devrini Onayla'),
        content: Text(
          'Grup kuruculuğunu $selectedLabel kişisine devretmek istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Devret'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.repository.transferGroupOwnership(
        groupId: data.group.id,
        newOwnerUserId: selected.userId!,
      );
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kuruculuk $selectedLabel kişisine devredildi.'),
        ),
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

  Future<void> _leaveGroup() async {
    final data = _data;
    if (data == null) return;
    final uid = widget.repository.currentUserId;
    final myMember = data.members
        .where((m) => m.userId == uid && m.isActive)
        .firstOrNull;
    if (myMember == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gruptan Ayrıl'),
        content: Text(
          '"${data.group.name}" grubundan ayrılmak istiyor musunuz? '
          'Geçmiş harcamalarınız korunur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ayrıl'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.repository.removeGroupMember(
        groupId: data.group.id,
        memberId: myMember.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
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

  Future<void> _openRecurringExpenses() async {
    final data = _data;
    if (data == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecurringExpensesScreen(
          group: data.group,
          repository: widget.repository,
        ),
      ),
    );
    await _loadData();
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
            if (data != null)
              PopupMenuButton<String>(
                tooltip: 'Grup ayarları',
                onSelected: (value) {
                  switch (value) {
                    case 'recurring':
                      _openRecurringExpenses();
                    case 'transfer':
                      _showTransferOwnershipDialog();
                    case 'archive':
                      _toggleArchive();
                    case 'leave':
                      _leaveGroup();
                  }
                },
                itemBuilder: (context) {
                  final uid = widget.repository.currentUserId;
                  final isCreator = data.group.createdBy == uid;
                  final hasActiveMe = data.members.any(
                    (m) => m.userId == uid && m.isActive,
                  );
                  return [
                    const PopupMenuItem(
                      value: 'recurring',
                      child: Text('Tekrarlayan Giderler'),
                    ),
                    if (isCreator)
                      const PopupMenuItem(
                        value: 'transfer',
                        child: Text('Kuruculuğu Devret'),
                      ),
                    if (isCreator)
                      PopupMenuItem(
                        value: 'archive',
                        child: Text(
                          group.isArchived ? 'Arşivden Çıkar' : 'Grubu Arşivle',
                        ),
                      ),
                    if (hasActiveMe)
                      const PopupMenuItem(
                        value: 'leave',
                        child: Text('Gruptan Ayrıl'),
                      ),
                  ];
                },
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
            ? OrtakErrorView(
                message: _errorMessage ?? 'Veri yüklenemedi.',
                onRetry: () {
                  setState(() => _isLoading = true);
                  _loadData();
                },
              )
            : TabBarView(
                children: [
                  _buildExpensesTab(data),
                  SharedSettlementView(
                    data: data,
                    repository: widget.repository,
                    onChanged: _loadData,
                  ),
                  SharedStatsScreen(
                    data: data,
                    currentUserId: widget.repository.currentUserId,
                  ),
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

  Future<void> _approveGuestClaim(GuestClaimRequest claim) async {
    try {
      await widget.repository.approveGuestClaim(claim.id);
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Misafir üye hesaba bağlandı.')),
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

  Future<void> _rejectGuestClaim(GuestClaimRequest claim) async {
    try {
      await widget.repository.rejectGuestClaim(claim.id);
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Eşleşme talebi reddedildi.')),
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

  Widget _buildExpensesTab(SharedGroupDetailData data) {
    final isCreator = data.group.createdBy == widget.repository.currentUserId;
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: data.members,
      currentUserId: widget.repository.currentUserId,
      profiles: data.memberProfiles,
    );
    final pendingClaims = isCreator
        ? data.guestClaimRequests.where((c) => c.isPending).toList()
        : const <GuestClaimRequest>[];

    if (data.expenses.isEmpty && pendingClaims.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Henüz harcama yok',
        subtitle: 'İlk harcamayı eklemek için sağ alttaki butonu kullanın.',
      );
    }

    final items = <Widget>[];
    if (pendingClaims.isNotEmpty) {
      items.add(
        Text(
          'Bekleyen Misafir Eşleşme Talepleri (${pendingClaims.length})',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      );
      items.add(const SizedBox(height: 8));
      for (final claim in pendingClaims) {
        final guestName = memberLabels[claim.guestMemberId] ?? 'Misafir';
        final requesterMember = data.members
            .where((m) => m.userId == claim.requesterUserId)
            .firstOrNull;
        final requesterName = requesterMember != null
            ? (memberLabels[requesterMember.id] ?? requesterMember.displayName)
            : (data.memberProfiles[claim.requesterUserId]?.fullName ??
                  'Kullanıcı');
        items.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.06),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$requesterName, "$guestName" kaydının kendisine ait olduğunu bildirdi.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => _rejectGuestClaim(claim),
                          child: const Text('Reddet'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _approveGuestClaim(claim),
                          child: const Text('Onayla'),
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
      items.add(const SizedBox(height: 6));
    }

    if (data.expenses.isEmpty) {
      items.add(
        const Padding(
          padding: EdgeInsets.only(top: 24),
          child: FintechEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Henüz harcama yok',
            subtitle: 'İlk harcamayı eklemek için sağ alttaki butonu kullanın.',
          ),
        ),
      );
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: items,
      );
    }

    items.addAll(_buildFilterControls(data, memberLabels));

    final filteredExpenses = ExpenseFilter.apply(
      expenses: data.expenses,
      splits: data.splits,
      criteria: _filterCriteria,
    );

    if (filteredExpenses.isEmpty) {
      items.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg),
          child: FintechEmptyState(
            icon: Icons.filter_list_off_rounded,
            title: AppStrings.filterEmptyTitle,
            subtitle: AppStrings.filterEmptySubtitle,
            action: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _clearFilters,
              icon: const Icon(Icons.filter_list_off_rounded),
              label: const Text(AppStrings.clearFilters),
            ),
          ),
        ),
      );
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: items,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      itemCount: items.length + filteredExpenses.length,
      separatorBuilder: (_, index) => index < items.length
          ? const SizedBox.shrink()
          : const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index < items.length) return items[index];
        final expense = filteredExpenses[index - items.length];
        final payerName = memberLabels[expense.payerMemberId] ?? 'Üye';
        final canManage = data.canManageExpense(
          expense,
          widget.repository.currentUserId,
        );
        final canCancelSettlement = data.canCancelSettlement(
          expense,
          widget.repository.currentUserId,
        );
        final colorScheme = Theme.of(context).colorScheme;
        final card = Card(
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
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    expense.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (data.isExpenseEdited(expense)) ...[
                  const SizedBox(width: AppSpacing.sm),
                  OrtakStatusBadge.edited(compact: true),
                ],
              ],
            ),
            subtitle: Text('$payerName • ${formatDate(expense.date)}'),
            trailing: Text(
              formatCurrency(expense.totalAmount),
              style: AppTheme.tabularStyle(
                TextStyle(
                  fontWeight: FontWeight.bold,
                  color: expense.isSettlement
                      ? AppTheme.positiveFor(context)
                      : AppTheme.neutralFor(context),
                ),
              ),
            ),
          ),
        );

        if (!canManage && !canCancelSettlement) return card;

        return Dismissible(
          key: ValueKey('shared-expense-${expense.id}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => expense.isSettlement
              ? _cancelSettlement(expense)
              : _deleteExpense(expense),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            decoration: BoxDecoration(
              color: colorScheme.error,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.delete_outline, color: colorScheme.onError),
          ),
          child: card,
        );
      },
    );
  }
}

class _InviteCodeDialog extends StatefulWidget {
  const _InviteCodeDialog({
    required this.group,
    required this.repository,
    required this.onRegenerated,
  });

  final SharedGroup group;
  final OrtakRepository repository;
  final Future<void> Function() onRegenerated;

  @override
  State<_InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState extends State<_InviteCodeDialog> {
  late String _inviteCode;
  bool _isRegenerating = false;

  @override
  void initState() {
    super.initState();
    _inviteCode = widget.group.inviteCode;
  }

  bool get _isCreator =>
      widget.group.createdBy == widget.repository.currentUserId;

  Future<void> _regenerate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: const Text('Davet Kodunu Yenile'),
        content: const Text(
          'Mevcut davet kodu geçersiz olacak ve yeni bir kod üretilecektir. '
          'Devam etmek istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(confirmContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(confirmContext).pop(true),
            child: const Text('Yenile'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isRegenerating = true);
    try {
      final newCode = await widget.repository.regenerateInviteCode(
        widget.group.id,
      );
      await widget.onRegenerated();
      if (!mounted) return;
      setState(() => _inviteCode = newCode);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Davet kodu yenilendi.')));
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
        setState(() => _isRegenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Gruba Davet Et',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.appColors.qrBackground,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SizedBox(
                    width: 160,
                    height: 160,
                    child: QrImageView(
                      data: _inviteCode,
                      version: QrVersions.auto,
                      size: 160,
                      backgroundColor: context.appColors.qrBackground,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SelectableText(
                  _inviteCode,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 3),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Arkadaşlarınız bu 6 haneli kodu girerek gruba katılabilir.',
                  textAlign: TextAlign.center,
                ),
                if (_isCreator) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isRegenerating ? null : _regenerate,
                    icon: _isRegenerating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Davet Kodunu Yenile'),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _inviteCode),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Davet kodu kopyalandı.'),
                          ),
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
                                'Ortak uygulamasında "${widget.group.name}" grubuna '
                                'katılmak için davet kodu: $_inviteCode',
                          ),
                        );
                      },
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Paylaş'),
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

class _GroupMembersSheet extends StatefulWidget {
  const _GroupMembersSheet({
    required this.data,
    required this.repository,
    required this.onChanged,
  });

  final SharedGroupDetailData data;
  final OrtakRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<_GroupMembersSheet> createState() => _GroupMembersSheetState();
}

class _GroupMembersSheetState extends State<_GroupMembersSheet> {
  final _guestController = TextEditingController();
  late SharedGroupDetailData _data;

  @override
  void initState() {
    super.initState();
    _data = widget.data;
  }

  @override
  void dispose() {
    _guestController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final updated = await widget.repository.getGroupDetail(_data.group.id);
    await widget.onChanged();
    if (!mounted) return;
    setState(() => _data = updated);
  }

  Future<void> _addGuest() async {
    final name = _guestController.text.trim();
    if (name.isEmpty) return;
    await widget.repository.addGroupMember(
      groupId: _data.group.id,
      draft: GroupMemberDraft(displayName: name, isGuest: true),
    );
    _guestController.clear();
    await _reload();
  }

  Future<void> _removeMember(SharedGroupMember member) async {
    try {
      await widget.repository.removeGroupMember(
        groupId: _data.group.id,
        memberId: member.id,
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${member.displayName} gruptan ayrıldı.')),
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

  Future<void> _claimGuest(SharedGroupMember guest) async {
    try {
      await widget.repository.requestGuestClaim(
        groupId: _data.group.id,
        guestMemberId: guest.id,
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Eşleşme talebi grup kurucusunun onayına gönderildi.'),
        ),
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

  Future<void> _approveClaim(GuestClaimRequest claim) async {
    try {
      await widget.repository.approveGuestClaim(claim.id);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Misafir üye hesaba bağlandı.')),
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

  Future<void> _rejectClaim(GuestClaimRequest claim) async {
    try {
      await widget.repository.rejectGuestClaim(claim.id);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Eşleşme talebi reddedildi.')),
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

  Future<void> _openAddPerson() async {
    final existingIds = _data.members
        .where((m) => m.isActive && m.userId != null)
        .map((m) => m.userId!)
        .toSet();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddPersonScreen(
          repository: widget.repository,
          targetGroupId: _data.group.id,
          existingMemberUserIds: existingIds,
          onPersonAddedToGroup: _reload,
        ),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final uid = widget.repository.currentUserId;
    final isCreator = _data.group.createdBy == uid;
    final members = _data.members;
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: members,
      currentUserId: uid,
      profiles: _data.memberProfiles,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: members,
      paletteLength: context.appColors.avatarPalette.length,
    );
    final activeCount = members.where((m) => m.isActive).length;
    final pendingByGuestId = {
      for (final c in _data.guestClaimRequests.where((c) => c.isPending))
        c.guestMemberId: c,
    };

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Grup Üyeleri ($activeCount aktif)',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _openAddPerson,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text(AppStrings.addPersonTitle),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: members.length,
              itemBuilder: (context, index) {
                final m = members[index];
                final pendingClaim = pendingByGuestId[m.id];
                final subtitleParts = <String>[
                  if (m.isGuest) 'Misafir üye',
                  if (m.hasLeft) 'Ayrıldı',
                  if (pendingClaim != null) 'Talep Bekliyor',
                ];
                final canClaim =
                    m.isGuest &&
                    m.isActive &&
                    m.userId == null &&
                    !isCreator &&
                    pendingClaim == null;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: MemberAvatar(
                    key: ValueKey('sheet-member-avatar-${m.id}'),
                    name: m.displayName,
                    colorIndex: colorIndices[m.id] ?? 0,
                    radius: 16,
                  ),
                  title: Text(
                    memberLabels[m.id] ?? m.displayName,
                    style: m.hasLeft
                        ? TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          )
                        : null,
                  ),
                  subtitle: subtitleParts.isEmpty
                      ? null
                      : Text(subtitleParts.join(' • ')),
                  trailing: m.isActive
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canClaim)
                              TextButton(
                                onPressed: () => _claimGuest(m),
                                child: const Text('Bu Benim'),
                              ),
                            if (isCreator && pendingClaim != null) ...[
                              TextButton(
                                onPressed: () => _rejectClaim(pendingClaim),
                                child: const Text('Reddet'),
                              ),
                              FilledButton(
                                onPressed: () => _approveClaim(pendingClaim),
                                child: const Text('Onayla'),
                              ),
                            ],
                            IconButton(
                              tooltip: 'Üyeyi çıkar',
                              icon: const Icon(Icons.person_remove_outlined),
                              onPressed: () => _removeMember(m),
                            ),
                          ],
                        )
                      : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
