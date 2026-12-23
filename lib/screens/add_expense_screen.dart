import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database_helper.dart';
import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/group.dart';
import '../models/member.dart';
import '../services/debt_simplifier.dart';
import '../services/formatters.dart';
import '../services/ocr_service.dart';
import '../widgets/receipt_image_viewer.dart';

enum _SplitMode { equal, custom }

class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({
    super.key,
    required this.group,
    required this.members,
    required this.databaseHelper,
    this.ocrService,
  });

  final Group group;
  final List<Member> members;
  final DatabaseHelper databaseHelper;
  final OcrService? ocrService;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final Map<int, TextEditingController> _customShareControllers = {};

  late String _selectedCategory;
  late DateTime _selectedDate;
  int? _selectedPayerId;
  late Set<int> _selectedMemberIds;
  _SplitMode _splitMode = _SplitMode.equal;
  String? _receiptImagePath;
  bool _isSaving = false;
  bool _isScanning = false;
  late final OcrService _ocrService;

  @override
  void initState() {
    super.initState();
    _ocrService = widget.ocrService ?? OcrService();
    _selectedCategory = ExpenseCategories.all.first;
    _selectedDate = DateTime.now();
    _selectedPayerId = widget.members.isNotEmpty
        ? widget.members.first.id
        : null;
    _selectedMemberIds = widget.members.map((m) => m.id!).toSet();
    for (final member in widget.members) {
      _customShareControllers[member.id!] = TextEditingController();
    }
    _amountController.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _titleController.dispose();
    _amountController.dispose();
    for (final controller in _customShareControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onAmountChanged() {
    setState(() {});
  }

  Future<void> _openReceiptScanSheet() async {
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
    await _scanReceiptFrom(source);
  }

  Future<void> _scanReceiptFrom(ImageSource source) async {
    setState(() => _isScanning = true);
    try {
      final result = await _ocrService.scanReceipt(source);
      if (result == null || !mounted) return;

      final parsed = result.parsedReceipt;
      final filledFields = <String>[];

      setState(() {
        _receiptImagePath = result.imagePath;
        if (parsed.merchantName != null && parsed.merchantName!.isNotEmpty) {
          _titleController.text = parsed.merchantName!;
          filledFields.add('başlık');
        }
        if (parsed.totalAmount != null) {
          _amountController.text = parsed.totalAmount!
              .toStringAsFixed(2)
              .replaceAll('.', ',');
          filledFields.add('tutar');
        }
        if (parsed.date != null) {
          _selectedDate = parsed.date!;
          filledFields.add('tarih');
        }
      });

      final message = filledFields.isEmpty
          ? 'Fiş eklendi ancak metin okunamadı. Bilgileri elle girebilirsiniz.'
          : 'Fiş tarandı! Otomatik doldurulan alanlar: ${filledFields.join(', ')}.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } on OcrException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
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

  List<Member> get _selectedMembers =>
      widget.members.where((m) => _selectedMemberIds.contains(m.id)).toList();

  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) return;

    final totalAmount = parseAmount(_amountController.text);
    if (totalAmount == null || totalAmount <= 0) {
      _showError('Geçerli bir tutar girin.');
      return;
    }

    if (_selectedPayerId == null) {
      _showError('Ödeyen kişiyi seçin.');
      return;
    }

    final participants = _selectedMembers;
    if (participants.isEmpty) {
      _showError('En az bir ortak üye seçmelisiniz.');
      return;
    }

    final splits = <ExpenseSplit>[];
    if (_splitMode == _SplitMode.equal) {
      final shares = DebtSimplifier.splitEqually(
        totalAmount,
        participants.length,
      );
      for (var i = 0; i < participants.length; i++) {
        splits.add(
          ExpenseSplit(
            expenseId: 0,
            memberId: participants[i].id!,
            shareAmount: shares[i],
          ),
        );
      }
    } else {
      var sumKurus = 0;
      for (final member in participants) {
        final raw = _customShareControllers[member.id!]?.text ?? '';
        final share = parseAmount(raw);
        if (share == null || share < 0) {
          _showError('${member.name} için geçerli bir pay tutarı girin.');
          return;
        }
        sumKurus += DebtSimplifier.toKurus(share);
        splits.add(
          ExpenseSplit(expenseId: 0, memberId: member.id!, shareAmount: share),
        );
      }

      final totalKurus = DebtSimplifier.toKurus(totalAmount);
      if ((sumKurus - totalKurus).abs() > 1) {
        _showError(
          'Özel payların toplamı (${formatCurrency(DebtSimplifier.fromKurus(sumKurus))}) '
          'harcama tutarına (${formatCurrency(totalAmount)}) eşit olmalıdır.',
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      await widget.databaseHelper.insertExpenseWithSplits(
        Expense(
          groupId: widget.group.id!,
          payerId: _selectedPayerId!,
          title: _titleController.text.trim(),
          totalAmount: totalAmount,
          category: _selectedCategory,
          date: _selectedDate,
          receiptImagePath: _receiptImagePath,
        ),
        splits,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _showError('Harcama kaydedilirken bir hata oluştu.');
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
    final equalPreviewShares = totalAmount > 0 && participants.isNotEmpty
        ? DebtSimplifier.splitEqually(totalAmount, participants.length)
        : const <double>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Harcama Ekle')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.document_scanner_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Fiş Tara (Kamera / Galeri)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _isScanning ? null : _openReceiptScanSheet,
                          icon: _isScanning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.camera_alt_outlined, size: 18),
                          label: Text(_isScanning ? 'Taranıyor...' : 'Tara'),
                        ),
                      ],
                    ),
                    if (_receiptImagePath != null) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            avatar: const Icon(
                              Icons.receipt_long_outlined,
                              size: 18,
                            ),
                            label: const Text('Fiş Görselini İncele'),
                            onPressed: () {
                              ReceiptImageViewer.show(
                                context,
                                imagePath: _receiptImagePath!,
                                title: _titleController.text.trim().isEmpty
                                    ? 'Taranan Fiş'
                                    : _titleController.text.trim(),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Fiş görselini kaldır',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              setState(() => _receiptImagePath = null);
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Başlık',
                hintText: 'Örn. Market alışverişi',
                prefixIcon: Icon(Icons.edit_note_rounded),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Lütfen bir başlık girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Tutar (₺)',
                hintText: '0,00',
                prefixIcon: Icon(Icons.payments_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final amount = parseAmount(value ?? '');
                if (amount == null || amount <= 0) {
                  return '0’dan büyük geçerli bir tutar girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            Text('Kategori', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ExpenseCategories.all.map((category) {
                return ChoiceChip(
                  label: Text(category),
                  selected: _selectedCategory == category,
                  onSelected: (_) {
                    setState(() => _selectedCategory = category);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Tarih'),
                subtitle: Text(formatDate(_selectedDate)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _pickDate,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _selectedPayerId,
              decoration: const InputDecoration(
                labelText: 'Ödeyen Kişi',
                prefixIcon: Icon(Icons.person_outline_rounded),
                border: OutlineInputBorder(),
              ),
              items: widget.members.map((member) {
                return DropdownMenuItem<int>(
                  value: member.id,
                  child: Text(member.name),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedPayerId = value);
              },
              validator: (value) =>
                  value == null ? 'Ödeyen kişiyi seçin.' : null,
            ),
            const SizedBox(height: 20),
            Text('Harcamaya Ortak Üyeler', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.members.map((member) {
                final isSelected = _selectedMemberIds.contains(member.id);
                return FilterChip(
                  label: Text(member.name),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedMemberIds.add(member.id!);
                      } else {
                        _selectedMemberIds.remove(member.id!);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text('Bölüştürme Tipi', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<_SplitMode>(
              segments: const [
                ButtonSegment(
                  value: _SplitMode.equal,
                  label: Text('Eşit'),
                  icon: Icon(Icons.balance_rounded),
                ),
                ButtonSegment(
                  value: _SplitMode.custom,
                  label: Text('Özel Pay'),
                  icon: Icon(Icons.tune_rounded),
                ),
              ],
              selected: {_splitMode},
              onSelectionChanged: (selection) {
                setState(() => _splitMode = selection.first);
              },
            ),
            const SizedBox(height: 12),
            if (_splitMode == _SplitMode.equal)
              if (equalPreviewShares.isNotEmpty)
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kişi Başı Pay Özeti',
                          style: theme.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        for (var i = 0; i < participants.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(participants[i].name),
                                Text(
                                  formatCurrency(equalPreviewShares[i]),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  'Pay özetini görmek için tutar ve ortak üye seçin.',
                  style: theme.textTheme.bodySmall,
                )
            else
              Column(
                children: participants.map((member) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      controller: _customShareControllers[member.id!],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '${member.name} payı (₺)',
                        hintText: '0,00',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (_splitMode != _SplitMode.custom) return null;
                        final share = parseAmount(value ?? '');
                        if (share == null || share < 0) {
                          return 'Geçerli bir tutar girin.';
                        }
                        return null;
                      },
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveExpense,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Kaydet'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
