import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ortak_repository.dart';
import '../models/expense.dart';
import '../models/shared_group.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';
import '../widgets/receipt_image_viewer.dart';

class SharedAddExpenseScreen extends StatefulWidget {
  const SharedAddExpenseScreen({
    super.key,
    required this.group,
    required this.members,
    required this.repository,
    this.ocrService,
  });

  final SharedGroup group;
  final List<SharedGroupMember> members;
  final OrtakRepository repository;
  final OcrService? ocrService;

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
  late DateTime _selectedDate;
  String? _payerMemberId;
  late Set<String> _selectedMemberIds;
  SplitType _splitType = SplitType.equal;
  String? _localReceiptPath;
  bool _isScanning = false;
  bool _isSaving = false;
  late final OcrService _ocrService;

  @override
  void initState() {
    super.initState();
    _ocrService = widget.ocrService ?? OcrService();
    _selectedCategory = ExpenseCategories.all.first;
    _selectedDate = DateTime.now();

    final currentUid = widget.repository.currentUserId;
    final me = widget.members.where((m) => m.userId == currentUid).firstOrNull;
    _payerMemberId = me?.id ?? widget.members.firstOrNull?.id;
    _selectedMemberIds = widget.members.map((m) => m.id).toSet();
    for (final member in widget.members) {
      _customControllers[member.id] = TextEditingController();
      _percentControllers[member.id] = TextEditingController();
    }
    _amountController.addListener(_onChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_onChanged);
    _titleController.dispose();
    _amountController.dispose();
    for (final controller in _customControllers.values) {
      controller.dispose();
    }
    for (final controller in _percentControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  List<SharedGroupMember> get _selectedMembers =>
      widget.members.where((m) => _selectedMemberIds.contains(m.id)).toList();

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

    final splitDrafts = <ExpenseSplitDraft>[];
    if (_splitType == SplitType.equal) {
      final shares = DebtSimplifier.splitEqually(
        totalAmount,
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
    } else if (_splitType == SplitType.custom) {
      var sumKurus = 0;
      for (final member in participants) {
        final share = parseAmount(_customControllers[member.id]?.text ?? '');
        if (share == null || share < 0) {
          _showError('${member.displayName} için geçerli bir tutar girin.');
          return;
        }
        sumKurus += DebtSimplifier.toKurus(share);
        splitDrafts.add(
          ExpenseSplitDraft(memberId: member.id, shareAmount: share),
        );
      }
      if ((sumKurus - DebtSimplifier.toKurus(totalAmount)).abs() > 1) {
        _showError(
          'Özel tutarların toplamı ${formatCurrency(totalAmount)} olmalıdır.',
        );
        return;
      }
    } else {
      final percents = <double>[];
      var percentSum = 0.0;
      for (final member in participants) {
        final pct = parseAmount(_percentControllers[member.id]?.text ?? '');
        if (pct == null || pct < 0) {
          _showError('${member.displayName} için geçerli bir yüzde girin.');
          return;
        }
        percents.add(pct);
        percentSum += pct;
      }
      if ((percentSum - 100.0).abs() > 0.01) {
        _showError(
          'Yüzdelerin toplamı %100 olmalıdır (girilen: %${percentSum.toStringAsFixed(1)}).',
        );
        return;
      }
      final shares = DebtSimplifier.splitByPercentages(totalAmount, percents);
      for (var i = 0; i < participants.length; i++) {
        splitDrafts.add(
          ExpenseSplitDraft(
            memberId: participants[i].id,
            shareAmount: shares[i],
            sharePercent: percents[i],
          ),
        );
      }
    }

    setState(() => _isSaving = true);
    try {
      String? receiptUrl;
      if (_localReceiptPath != null) {
        receiptUrl = await widget.repository.uploadReceiptImage(
          groupId: widget.group.id,
          localFilePath: _localReceiptPath!,
        );
      }

      await widget.repository.addExpenseWithSplits(
        groupId: widget.group.id,
        payerMemberId: _payerMemberId!,
        title: _titleController.text.trim(),
        totalAmount: totalAmount,
        category: _selectedCategory,
        splitType: _splitType,
        date: _selectedDate,
        receiptImageUrl: receiptUrl,
        splits: splitDrafts,
      );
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
    final theme = Theme.of(context);
    final totalAmount = parseAmount(_amountController.text) ?? 0;
    final participants = _selectedMembers;
    final equalShares = totalAmount > 0 && participants.isNotEmpty
        ? DebtSimplifier.splitEqually(totalAmount, participants.length)
        : const <double>[];

    return Scaffold(
      appBar: AppBar(title: Text('${widget.group.name} • Harcama Ekle')),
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
                    onSelected: (_) => setState(() => _selectedCategory = cat),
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
                    decoration: const InputDecoration(
                      labelText: 'Ödeyen',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    items: widget.members
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.id,
                            child: Text(m.displayName),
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
              children: widget.members.map((member) {
                final isSelected = _selectedMemberIds.contains(member.id);
                return FilterChip(
                  label: Text(member.displayName),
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
                ButtonSegment(value: SplitType.equal, label: Text('Eşit')),
                ButtonSegment(
                  value: SplitType.custom,
                  label: Text('Özel Tutar'),
                ),
                ButtonSegment(
                  value: SplitType.percent,
                  label: Text('Yüzde (%)'),
                ),
              ],
              selected: {_splitType},
              onSelectionChanged: (selection) {
                setState(() => _splitType = selection.first);
              },
            ),
            const SizedBox(height: 12),
            if (_splitType == SplitType.equal && equalShares.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (var i = 0; i < participants.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(participants[i].displayName),
                              Text(
                                formatCurrency(equalShares[i]),
                                style: AppTheme.tabularStyle(
                                  const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              )
            else if (_splitType == SplitType.custom)
              Column(
                children: participants.map((member) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      controller: _customControllers[member.id],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '${member.displayName} tutarı (₺)',
                        hintText: '0,00',
                      ),
                    ),
                  );
                }).toList(),
              )
            else
              Column(
                children: participants.map((member) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      controller: _percentControllers[member.id],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '${member.displayName} yüzdesi (%)',
                        hintText: '50',
                        suffixText: '%',
                      ),
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
