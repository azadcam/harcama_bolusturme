import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/expense.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/expense_preferences_service.dart';
import '../services/formatters.dart';
import '../services/member_display_helper.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/receipt_image_viewer.dart';

class SharedAddExpenseScreen extends StatefulWidget {
  const SharedAddExpenseScreen({
    super.key,
    required this.group,
    required this.members,
    required this.repository,
    this.ocrService,
    this.editingExpense,
    this.existingSplits,
    this.autofocusAmount = false,
    this.initialCategory,
  });

  final SharedGroup group;
  final List<SharedGroupMember> members;
  final OrtakRepository repository;
  final OcrService? ocrService;
  final SharedExpense? editingExpense;
  final List<SharedExpenseSplit>? existingSplits;
  final bool autofocusAmount;
  final String? initialCategory;

  @override
  State<SharedAddExpenseScreen> createState() => _SharedAddExpenseScreenState();
}

class _SharedAddExpenseScreenState extends State<SharedAddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final Map<String, TextEditingController> _customControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};

  late String _selectedCategory;
  bool _categoryTouchedByUser = false;
  late DateTime _selectedDate;
  String? _payerMemberId;
  late Set<String> _selectedMemberIds;
  SplitType _splitType = SplitType.equal;
  String? _splitModeError;
  String? _localReceiptPath;
  bool _isScanning = false;
  bool _isSaving = false;
  late final OcrService _ocrService;

  bool get _isEditing => widget.editingExpense != null;

  List<SharedGroupMember> get _selectableMembers {
    final editing = widget.editingExpense;
    if (editing == null) {
      return widget.members.where((m) => m.isActive).toList();
    }
    final referencedIds = <String>{
      editing.payerMemberId,
      ...(widget.existingSplits ?? const []).map((s) => s.memberId),
    };
    return widget.members
        .where((m) => m.isActive || referencedIds.contains(m.id))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _ocrService = widget.ocrService ?? OcrService();
    final editing = widget.editingExpense;
    final existingSplits =
        widget.existingSplits ?? const <SharedExpenseSplit>[];
    final availableMembers = _selectableMembers;

    if (editing != null) {
      _titleController.text = editing.title;
      _amountController.text = editing.totalAmount
          .toStringAsFixed(2)
          .replaceAll('.', ',');
      _selectedCategory = ExpenseCategories.all.contains(editing.category)
          ? editing.category
          : ExpenseCategories.all.first;
      _selectedDate = editing.date;
      _payerMemberId = editing.payerMemberId;
      _splitType = editing.splitType;
      _localReceiptPath = editing.receiptImageUrl;
      _selectedMemberIds = existingSplits.isNotEmpty
          ? existingSplits.map((s) => s.memberId).toSet()
          : availableMembers.map((m) => m.id).toSet();
    } else {
      final preferred = widget.initialCategory;
      _selectedCategory =
          (preferred != null && ExpenseCategories.all.contains(preferred))
          ? preferred
          : ExpenseCategories.all.first;
      _selectedDate = DateTime.now();
      final currentUid = widget.repository.currentUserId;
      final me = availableMembers
          .where((m) => m.userId == currentUid)
          .firstOrNull;
      _payerMemberId = me?.id ?? availableMembers.firstOrNull?.id;
      _selectedMemberIds = availableMembers.map((m) => m.id).toSet();
      if (preferred == null) {
        _loadPreferredCategory();
      }
    }

    final splitByMember = {for (final s in existingSplits) s.memberId: s};
    for (final member in availableMembers) {
      final customController = TextEditingController();
      final percentController = TextEditingController();
      final existing = splitByMember[member.id];
      if (existing != null) {
        if (editing?.splitType == SplitType.custom) {
          customController.text = existing.shareAmount
              .toStringAsFixed(2)
              .replaceAll('.', ',');
        } else if (editing?.splitType == SplitType.percent &&
            existing.sharePercent != null) {
          percentController.text = existing.sharePercent!
              .toStringAsFixed(2)
              .replaceAll('.', ',');
        }
      }
      customController.addListener(_onChanged);
      percentController.addListener(_onChanged);
      _customControllers[member.id] = customController;
      _percentControllers[member.id] = percentController;
    }
    _amountController.addListener(_onChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_onChanged);
    _titleController.dispose();
    _amountController.dispose();
    for (final controller in _customControllers.values) {
      controller
        ..removeListener(_onChanged)
        ..dispose();
    }
    for (final controller in _percentControllers.values) {
      controller
        ..removeListener(_onChanged)
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _loadPreferredCategory() async {
    final last = await ExpensePreferencesService.getLastCategory();
    if (!mounted || _categoryTouchedByUser || last == null) return;
    if (ExpenseCategories.all.contains(last) && _selectedCategory != last) {
      setState(() => _selectedCategory = last);
    }
  }

  void _onChanged() {
    if (_splitModeError != null) {
      _splitModeError = null;
    }
    setState(() {});
  }

  void _clearControllers(Map<String, TextEditingController> controllers) {
    for (final controller in controllers.values) {
      controller
        ..removeListener(_onChanged)
        ..clear()
        ..addListener(_onChanged);
    }
  }

  void _onSplitTypeChanged(SplitType nextType) {
    if (nextType == _splitType) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    switch (_splitType) {
      case SplitType.equal:
        break;
      case SplitType.custom:
        _clearControllers(_customControllers);
      case SplitType.percent:
        _clearControllers(_percentControllers);
    }
    setState(() {
      _splitType = nextType;
      _splitModeError = null;
    });
  }

  List<SharedGroupMember> get _selectedMembers => _selectableMembers
      .where((m) => _selectedMemberIds.contains(m.id))
      .toList();

  ({int remainingKurus, bool hasInvalid}) _computeCustomRemaining(
    int totalKurus,
    List<SharedGroupMember> participants,
  ) {
    var sumKurus = 0;
    var hasInvalid = false;
    for (final member in participants) {
      final raw = _customControllers[member.id]?.text.trim() ?? '';
      if (raw.isEmpty) continue;
      final share = parseAmount(raw);
      if (share == null || share < 0) {
        hasInvalid = true;
        continue;
      }
      sumKurus += DebtSimplifier.toKurus(share);
    }
    return (remainingKurus: totalKurus - sumKurus, hasInvalid: hasInvalid);
  }

  ({int remainingBp, bool hasInvalid}) _computePercentRemaining(
    List<SharedGroupMember> participants,
  ) {
    var sumBp = 0;
    var hasInvalid = false;
    for (final member in participants) {
      final raw = _percentControllers[member.id]?.text.trim() ?? '';
      if (raw.isEmpty) continue;
      final pct = parseAmount(raw);
      if (pct == null || pct < 0) {
        hasInvalid = true;
        continue;
      }
      sumBp += DebtSimplifier.toBasisPoints(pct);
    }
    return (remainingBp: 10000 - sumBp, hasInvalid: hasInvalid);
  }

  bool get _canSave {
    final totalAmount = parseAmount(_amountController.text);
    final totalKurus = totalAmount == null
        ? 0
        : DebtSimplifier.toKurus(totalAmount);
    final participants = _selectedMembers;
    if (totalKurus <= 0 || participants.isEmpty) {
      return false;
    }
    return switch (_splitType) {
      SplitType.equal => true,
      SplitType.custom => () {
        final status = _computeCustomRemaining(totalKurus, participants);
        return !status.hasInvalid && status.remainingKurus == 0;
      }(),
      SplitType.percent => () {
        final status = _computePercentRemaining(participants);
        return !status.hasInvalid && status.remainingBp == 0;
      }(),
    };
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _openScanSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Kamera ile Çek'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden Seç'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _isScanning = true);
    try {
      final result = await _ocrService.scanReceipt(source);
      if (result == null || !mounted) return;
      final parsed = result.parsedReceipt;
      setState(() {
        _localReceiptPath = result.imagePath;
        if (parsed.merchantName != null && parsed.merchantName!.isNotEmpty) {
          _titleController.text = parsed.merchantName!;
        }
        if (parsed.totalAmount != null) {
          _amountController.text = parsed.totalAmount!
              .toStringAsFixed(2)
              .replaceAll('.', ',');
        }
        if (parsed.date != null) {
          _selectedDate = parsed.date!;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            parsed.hasAnyField ? 'Fiş tarandı ve bilgiler dolduruldu.' : 'Fiş eklendi, metin okunamadı. Bilgileri elle girebilirsiniz.',
          ),
        ),
      );
    } on OcrException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final totalAmount = parseAmount(_amountController.text);
    if (totalAmount == null || totalAmount <= 0) {
      _showError('Geçerli bir tutar girin.');
      return;
    }
    if (_payerMemberId == null) {
      _showError('Ödeyen kişiyi seçin.');
      return;
    }
    final participants = _selectedMembers;
    if (participants.isEmpty) {
      _showError('En az bir ortak üye seçmelisiniz.');
      return;
    }

    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: _selectableMembers,
      currentUserId: widget.repository.currentUserId,
    );
    final splitDrafts = <ExpenseSplitDraft>[];
    switch (_splitType) {
      case SplitType.equal:
        final shares = DebtSimplifier.splitEqually(
          DebtSimplifier.fromKurus(totalKurus),
          participants.length,
        );
        for (var i = 0; i < participants.length; i++) {
          splitDrafts.add(
            ExpenseSplitDraft(
              memberId: participants[i].id,
              shareAmount: shares[i],
            ),
          );
        }
      case SplitType.custom:
        var sumKurus = 0;
        for (final member in participants) {
          final raw = _customControllers[member.id]?.text.trim() ?? '';
          final share = raw.isEmpty ? 0.0 : parseAmount(raw);
          if (share == null || share < 0) {
            final label = memberLabels[member.id] ?? member.displayName;
            final msg = '$label için geçerli bir tutar girin.';
            setState(() => _splitModeError = msg);
            _showError(msg);
            return;
          }
          final shareKurus = DebtSimplifier.toKurus(share);
          sumKurus += shareKurus;
          splitDrafts.add(
            ExpenseSplitDraft(
              memberId: member.id,
              shareAmount: DebtSimplifier.fromKurus(shareKurus),
            ),
          );
        }
        if (sumKurus != totalKurus) {
          final msg =
              'Özel tutarların toplamı ${formatCurrency(DebtSimplifier.fromKurus(totalKurus))} olmalıdır.';
          setState(() => _splitModeError = msg);
          _showError(msg);
          return;
        }
      case SplitType.percent:
        final percents = <double>[];
        var percentBpSum = 0;
        for (final member in participants) {
          final raw = _percentControllers[member.id]?.text.trim() ?? '';
          final pct = raw.isEmpty ? 0.0 : parseAmount(raw);
          if (pct == null || pct < 0) {
            final label = memberLabels[member.id] ?? member.displayName;
            final msg = '$label için geçerli bir yüzde girin.';
            setState(() => _splitModeError = msg);
            _showError(msg);
            return;
          }
          percents.add(pct);
          percentBpSum += DebtSimplifier.toBasisPoints(pct);
        }
        if (percentBpSum != 10000) {
          final msg =
              'Yüzdelerin toplamı %100 olmalıdır (girilen: %${(percentBpSum / 100).toStringAsFixed(2)}).';
          setState(() => _splitModeError = msg);
          _showError(msg);
          return;
        }
        final shares = DebtSimplifier.splitByPercentages(
          DebtSimplifier.fromKurus(totalKurus),
          percents,
        );
        for (var i = 0; i < participants.length; i++) {
          splitDrafts.add(
            ExpenseSplitDraft(
              memberId: participants[i].id,
              shareAmount: shares[i],
              sharePercent: DebtSimplifier.toBasisPoints(percents[i]) / 100.0,
            ),
          );
        }
    }

    setState(() => _isSaving = true);
    try {
      String? receiptUrl = _localReceiptPath;
      final originalReceipt = widget.editingExpense?.receiptImageUrl;
      if (_localReceiptPath != null && _localReceiptPath != originalReceipt) {
        receiptUrl = await widget.repository.uploadReceiptImage(
          groupId: widget.group.id,
          localFilePath: _localReceiptPath!,
        );
      }

      if (_isEditing) {
        await widget.repository.updateExpenseWithSplits(
          groupId: widget.group.id,
          expenseId: widget.editingExpense!.id,
          payerMemberId: _payerMemberId!,
          title: _titleController.text.trim(),
          totalAmount: DebtSimplifier.fromKurus(totalKurus),
          category: _selectedCategory,
          splitType: _splitType,
          date: _selectedDate,
          receiptImageUrl: receiptUrl,
          splits: splitDrafts,
        );
      } else {
        await widget.repository.addExpenseWithSplits(
          groupId: widget.group.id,
          payerMemberId: _payerMemberId!,
          title: _titleController.text.trim(),
          totalAmount: DebtSimplifier.fromKurus(totalKurus),
          category: _selectedCategory,
          splitType: _splitType,
          date: _selectedDate,
          receiptImageUrl: receiptUrl,
          splits: splitDrafts,
        );
        await ExpensePreferencesService.saveLastSelection(
          groupId: widget.group.id,
          category: _selectedCategory,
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

  Widget _buildSplitModeSection(
    BuildContext context,
    List<SharedGroupMember> participants,
    List<double> equalShares,
    int totalKurus,
    Map<String, String> memberLabels,
  ) {
    return switch (_splitType) {
      SplitType.equal => _buildEqualSplitSection(
        context,
        participants,
        equalShares,
        memberLabels,
      ),
      SplitType.custom => _buildCustomSplitSection(
        context,
        participants,
        totalKurus,
        memberLabels,
      ),
      SplitType.percent => _buildPercentSplitSection(
        context,
        participants,
        totalKurus,
        memberLabels,
      ),
    };
  }

  Widget _buildEqualSplitSection(
    BuildContext context,
    List<SharedGroupMember> participants,
    List<double> equalShares,
    Map<String, String> memberLabels,
  ) {
    if (equalShares.isNotEmpty) {
      return _SplitPreviewCard(
        title: AppStrings.splitPreviewTitle,
        entries: [
          for (var i = 0; i < participants.length; i++)
            (
              name:
                  memberLabels[participants[i].id] ??
                  participants[i].displayName,
              amount: equalShares[i],
              detail: null,
            ),
        ],
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: context.appColors.mutedText,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                participants.isEmpty
                    ? AppStrings.equalSplitSelectParticipantHint
                    : AppStrings.equalSplitEnterAmountHint,
                style: AppTypography.mutedCaption(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomSplitSection(
    BuildContext context,
    List<SharedGroupMember> participants,
    int totalKurus,
    Map<String, String> memberLabels,
  ) {
    final customStatus = _computeCustomRemaining(totalKurus, participants);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RemainingBanner(
          isBalanced:
              totalKurus > 0 &&
              !customStatus.hasInvalid &&
              customStatus.remainingKurus == 0,
          text:
              _splitModeError ??
              (customStatus.hasInvalid
                  ? 'Geçersiz tutar girildi'
                  : customStatus.remainingKurus == 0 && totalKurus > 0
                  ? 'Kalan: 0,00 ₺ (Tam eşleşti)'
                  : customStatus.remainingKurus > 0
                  ? 'Kalan: ${formatCurrency(DebtSimplifier.fromKurus(customStatus.remainingKurus))}'
                  : 'Fazla: ${formatCurrency(DebtSimplifier.fromKurus(-customStatus.remainingKurus))}'),
        ),
        const SizedBox(height: AppSpacing.md),
        ...participants.map((member) {
          final label = memberLabels[member.id] ?? member.displayName;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: TextFormField(
              controller: _customControllers[member.id],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '$label tutarı (₺)',
                hintText: '0,00',
              ),
            ),
          );
        }),
        if (participants.isNotEmpty)
          _SplitPreviewCard(
            title: AppStrings.splitPreviewTitle,
            entries: [
              for (final member in participants)
                (
                  name: memberLabels[member.id] ?? member.displayName,
                  amount: () {
                    final raw =
                        _customControllers[member.id]?.text.trim() ?? '';
                    final parsed = parseAmount(raw);
                    if (parsed == null || parsed < 0) return 0.0;
                    return DebtSimplifier.fromKurus(
                      DebtSimplifier.toKurus(parsed),
                    );
                  }(),
                  detail: null,
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildPercentSplitSection(
    BuildContext context,
    List<SharedGroupMember> participants,
    int totalKurus,
    Map<String, String> memberLabels,
  ) {
    final percentStatus = _computePercentRemaining(participants);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RemainingBanner(
          isBalanced:
              !percentStatus.hasInvalid && percentStatus.remainingBp == 0,
          text:
              _splitModeError ??
              (percentStatus.hasInvalid
                  ? 'Geçersiz yüzde girildi'
                  : percentStatus.remainingBp == 0
                  ? 'Kalan: %0,00 (Tam eşleşti)'
                  : percentStatus.remainingBp > 0
                  ? 'Kalan: %${(percentStatus.remainingBp / 100).toStringAsFixed(2).replaceAll('.', ',')}'
                  : 'Fazla: %${(-percentStatus.remainingBp / 100).toStringAsFixed(2).replaceAll('.', ',')}'),
        ),
        const SizedBox(height: AppSpacing.md),
        ...participants.map((member) {
          final label = memberLabels[member.id] ?? member.displayName;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: TextFormField(
              controller: _percentControllers[member.id],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '$label yüzdesi (%)',
                hintText: '50',
                suffixText: '%',
              ),
            ),
          );
        }),
        if (totalKurus > 0 && participants.isNotEmpty)
          _SplitPreviewCard(
            title: AppStrings.splitPreviewTitle,
            entries: () {
              final percents = participants.map((m) {
                final raw = _percentControllers[m.id]?.text.trim() ?? '';
                final parsed = parseAmount(raw);
                return (parsed == null || parsed < 0) ? 0.0 : parsed;
              }).toList();
              final shares =
                  (!percentStatus.hasInvalid && percentStatus.remainingBp == 0)
                  ? DebtSimplifier.splitByPercentages(
                      DebtSimplifier.fromKurus(totalKurus),
                      percents,
                    )
                  : [
                      for (final p in percents)
                        DebtSimplifier.fromKurus(
                          (totalKurus * DebtSimplifier.toBasisPoints(p) / 10000)
                              .round(),
                        ),
                    ];
              return [
                for (var i = 0; i < participants.length; i++)
                  (
                    name:
                        memberLabels[participants[i].id] ??
                        participants[i].displayName,
                    amount: shares[i],
                    detail:
                        '%${percents[i].toStringAsFixed(2).replaceAll('.', ',')}',
                  ),
              ];
            }(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalAmount = parseAmount(_amountController.text) ?? 0;
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    final selectableMembers = _selectableMembers;
    final memberLabels = MemberDisplayHelper.buildLabels(
      members: selectableMembers,
      currentUserId: widget.repository.currentUserId,
    );
    final colorIndices = MemberDisplayHelper.assignColorIndices(
      members: selectableMembers,
      paletteLength: context.appColors.avatarPalette.length,
    );
    final participants = _selectedMembers;
    final equalShares = totalKurus > 0 && participants.isNotEmpty
        ? DebtSimplifier.splitEqually(
            DebtSimplifier.fromKurus(totalKurus),
            participants.length,
          )
        : const <double>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? '${widget.group.name} • Harcama Düzenle'
              : '${widget.group.name} • Harcama Ekle',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextFormField(
                      controller: _amountController,
                      autofocus: widget.autofocusAmount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.center,
                      style: AppTheme.tabularStyle(
                        theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Tutar (₺)',
                        hintText: '0,00',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                      validator: (value) {
                        final amount = parseAmount(value ?? '');
                        if (amount == null || amount <= 0) {
                          return '0’dan büyük geçerli bir tutar girin.';
                        }
                        return null;
                      },
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _isScanning ? null : _openScanSheet,
                          icon: _isScanning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.document_scanner_outlined),
                          label: Text(
                            _isScanning ? 'Taranıyor...' : 'Fiş Tara',
                          ),
                        ),
                        if (_localReceiptPath != null) ...[
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.image_outlined, size: 16),
                            label: const Text('Görsel'),
                            onPressed: () {
                              ReceiptImageViewer.show(
                                context,
                                imagePath: _localReceiptPath!,
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Başlık',
                hintText: 'Örn. Market alışverişi',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Lütfen bir başlık girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ExpenseCategories.all.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = ExpenseCategories.all[index];
                  return ChoiceChip(
                    label: Text(cat),
                    selected: _selectedCategory == cat,
                    onSelected: (_) => setState(() {
                      _categoryTouchedByUser = true;
                      _selectedCategory = cat;
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _payerMemberId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Ödeyen',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    items: selectableMembers
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.id,
                            child: Row(
                              children: [
                                MemberAvatar(
                                  key: ValueKey('payer-avatar-${m.id}'),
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
                    onChanged: (value) =>
                        setState(() => _payerMemberId = value),
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 18),
                        const SizedBox(width: 6),
                        Text(formatDate(_selectedDate)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Katılımcılar', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: selectableMembers.map((member) {
                final isSelected = _selectedMemberIds.contains(member.id);
                return FilterChip(
                  avatar: MemberAvatar(
                    key: ValueKey('participant-avatar-${member.id}'),
                    name: member.displayName,
                    colorIndex: colorIndices[member.id] ?? 0,
                    radius: 11,
                    fontSize: 9,
                  ),
                  label: Text(memberLabels[member.id] ?? member.displayName),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedMemberIds.add(member.id);
                      } else {
                        _selectedMemberIds.remove(member.id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SegmentedButton<SplitType>(
              segments: const [
                ButtonSegment(
                  value: SplitType.equal,
                  label: Text(AppStrings.splitEqual),
                ),
                ButtonSegment(
                  value: SplitType.custom,
                  label: Text(AppStrings.splitCustom),
                ),
                ButtonSegment(
                  value: SplitType.percent,
                  label: Text(AppStrings.splitPercent),
                ),
              ],
              selected: {_splitType},
              onSelectionChanged: (selection) {
                _onSplitTypeChanged(selection.first);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            KeyedSubtree(
              key: ValueKey('split-mode-${_splitType.value}'),
              child: _buildSplitModeSection(
                context,
                participants,
                equalShares,
                totalKurus,
                memberLabels,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            FilledButton.icon(
              onPressed: (_isSaving || !_canSave) ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_isEditing ? 'Güncelle' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitPreviewCard extends StatelessWidget {
  const _SplitPreviewCard({required this.title, required this.entries});

  final String title;
  final List<({String name, double amount, String? detail})> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppTypography.sectionTitle(context)),
            const SizedBox(height: AppSpacing.sm),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        entry.detail == null
                            ? entry.name
                            : '${entry.name} (${entry.detail})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      formatCurrency(entry.amount),
                      style: AppTypography.tabular(
                        theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.neutralFor(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RemainingBanner extends StatelessWidget {
  const _RemainingBanner({required this.isBalanced, required this.text});

  final bool isBalanced;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = isBalanced
        ? AppTheme.positiveFor(context)
        : AppTheme.negativeFor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            isBalanced
                ? Icons.check_circle_outline_rounded
                : Icons.error_outline_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTheme.tabularStyle(
                TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
