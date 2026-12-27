import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_strings.dart';
import '../constants/privacy_texts.dart';
import '../data/ortak_repository.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/iban_helper.dart';
import '../services/theme_controller.dart';
import '../services/user_data_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ortak_error_view.dart';
import '../widgets/ortak_state_views.dart';
import 'add_person_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.repository,
    required this.themeController,
    required this.onSignedOut,
    this.onExportData,
    this.onExportFile,
    this.onGroupCreated,
  });

  final OrtakRepository repository;
  final ThemeController themeController;
  final VoidCallback onSignedOut;
  final Future<void> Function(String jsonContent)? onExportData;
  final Future<void> Function(XFile file, String content)? onExportFile;
  final void Function(SharedGroup group)? onGroupCreated;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ibanController = TextEditingController();
  final _bankController = TextEditingController();
  final _holderController = TextEditingController();

  UserProfile? _profile;
  bool _isIbanVisible = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isExporting = false;
  String? _errorMessage;
  IbanValidationStatus _ibanStatus = IbanValidationStatus.empty;
  int _ibanRemainingDigits = 0;
  String? _suggestedBankName;
  String? _lastSuggestedForIban;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ibanController.dispose();
    _bankController.dispose();
    _holderController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.repository.getMyProfile();
      if (!mounted) return;
      if (profile != null) {
        _nameController.text = profile.fullName;
        // Kayıtlı IBAN varsayılan olarak maskeli gösterilir; input boş bırakılır.
        _ibanController.clear();
        _bankController.text = profile.bankName ?? '';
        _holderController.text = profile.ibanHolderName ?? '';
      }
      setState(() {
        _profile = profile;
        _isIbanVisible = false;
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

  Future<bool> _confirmIbanConsent() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(PrivacyTexts.ibanConsentTitle),
        content: const SingleChildScrollView(
          child: Text(PrivacyTexts.ibanConsentBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Onaylıyorum ve Kaydet'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final rawIban = _ibanController.text.trim();
    final previousIban = _profile?.iban == null
        ? null
        : IbanHelper.normalize(_profile!.iban!);
    final normalizedNewIban = rawIban.isEmpty
        ? previousIban
        : IbanHelper.normalize(rawIban);

    if (rawIban.isNotEmpty &&
        normalizedNewIban != null &&
        normalizedNewIban != previousIban) {
      final consented = await _confirmIbanConsent();
      if (!consented || !mounted) return;
    }

    setState(() => _isSaving = true);
    try {
      final updated = await widget.repository.updateMyProfile(
        fullName: _nameController.text,
        iban: normalizedNewIban,
        bankName: _bankController.text,
        ibanHolderName: _holderController.text,
      );
      if (!mounted) return;
      _ibanController.clear();
      setState(() {
        _profile = updated;
        _isIbanVisible = false;
        _ibanStatus = IbanValidationStatus.empty;
        _ibanRemainingDigits = 0;
        _suggestedBankName = null;
        _lastSuggestedForIban = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil bilgileri kaydedildi.')),
      );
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

  Future<void> _exportMyData() async {
    final profile = _profile;
    if (profile == null) return;

    setState(() => _isExporting = true);
    try {
      final groups = await widget.repository.getGroupsWithDetails(
        includeArchived: true,
      );
      final friends = await widget.repository.getFriends();
      final jsonContent = UserDataExportService.buildExportJson(
        profile: profile,
        groups: groups,
        friends: friends,
      );
      final bytes = Uint8List.fromList(utf8.encode(jsonContent));
      final XFile exportFile;
      if (kIsWeb) {
        exportFile = XFile.fromData(
          bytes,
          mimeType: 'application/json',
          name: AppStrings.exportFileName,
        );
      } else {
        final tempFile = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}${AppStrings.exportFileName}',
        );
        tempFile.writeAsBytesSync(bytes, flush: true);
        exportFile = XFile(
          tempFile.path,
          mimeType: 'application/json',
          name: AppStrings.exportFileName,
        );
      }
      final fileExporter = widget.onExportFile;
      final textExporter = widget.onExportData;
      if (fileExporter != null) {
        await fileExporter(exportFile, jsonContent);
      } else if (textExporter != null) {
        await textExporter(jsonContent);
      } else {
        await SharePlus.instance.share(
          ShareParams(
            files: [exportFile],
            fileNameOverrides: const [AppStrings.exportFileName],
            subject: AppStrings.exportFileSubject,
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.dataExportReadyMessage)),
      );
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
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _copyUserCode() async {
    final code = _profile?.userCode;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$code panoya kopyalandı.')));
  }

  Future<void> _signOut() async {
    try {
      await widget.repository.signOut();
      if (!mounted) return;
      widget.onSignedOut();
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: _isLoading
          ? const OrtakSkeletonLoader()
          : _errorMessage != null
          ? OrtakErrorView(
              message: _errorMessage!,
              onRetry: () {
                setState(() => _isLoading = true);
                _loadProfile();
              },
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (_profile != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _profile!.fullName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _profile!.email,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.appColors.qrBackground,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: QrImageView(
                              data: _profile!.userCode,
                              version: QrVersions.auto,
                              size: 140,
                              backgroundColor: context.appColors.qrBackground,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SelectableText(
                                _profile!.userCode,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                tooltip: AppStrings.copyUserCodeTooltip,
                                onPressed: _copyUserCode,
                                icon: const Icon(Icons.copy_rounded, size: 18),
                              ),
                            ],
                          ),
                          Text(
                            AppStrings.shareUserCodeHint,
                            style: theme.textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    minVerticalPadding: 12,
                    leading: const Icon(Icons.person_add_alt_1_outlined),
                    title: const Text(AppStrings.addPersonTitle),
                    subtitle: const Text(AppStrings.addPersonSubtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => AddPersonScreen(
                            repository: widget.repository,
                            onGroupCreated: widget.onGroupCreated,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            AppStrings.profileAndPaymentTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'IBAN bilginiz yalnızca ortak gruplardaki üyelerle paylaşılır.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (_profile?.hasIban == true) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: AppRadii.buttonBorder,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          AppStrings.savedIbanLabel,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _isIbanVisible
                                              ? IbanHelper.format(
                                                  _profile!.iban!,
                                                )
                                              : IbanHelper.mask(
                                                  _profile!.iban!,
                                                ),
                                          style: AppTypography.tabular(
                                            theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.5,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                    ),
                                    onPressed: () => setState(
                                      () => _isIbanVisible = !_isIbanVisible,
                                    ),
                                    icon: Icon(
                                      _isIbanVisible
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _isIbanVisible
                                          ? AppStrings.hideIban
                                          : AppStrings.showIban,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Ad Soyad',
                              prefixIcon: Icon(Icons.person_outline),
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().length < 2) {
                                return 'Ad soyad en az 2 karakter olmalıdır.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _ibanController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: AppStrings.ibanLabel,
                              hintText: AppStrings.ibanChangeHint,
                              prefixIcon: Icon(Icons.account_balance_outlined),
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              final normalized = IbanHelper.normalize(value);
                              if (normalized.length <= 26) {
                                final formatted = IbanHelper.format(normalized);
                                if (formatted != value) {
                                  _ibanController.value = TextEditingValue(
                                    text: formatted,
                                    selection: TextSelection.collapsed(
                                      offset: formatted.length,
                                    ),
                                  );
                                }
                              }
                              final status = IbanHelper.inspectTurkishIban(
                                normalized,
                              );
                              final remaining = (26 - normalized.length).clamp(
                                0,
                                26,
                              );
                              String? suggestedBank;
                              if (status == IbanValidationStatus.valid) {
                                suggestedBank = IbanHelper.suggestBankName(
                                  normalized,
                                );
                                if (suggestedBank != null &&
                                    normalized != _lastSuggestedForIban) {
                                  _lastSuggestedForIban = normalized;
                                  _bankController.text = suggestedBank;
                                }
                              } else {
                                _lastSuggestedForIban = null;
                              }
                              setState(() {
                                _ibanStatus = status;
                                _ibanRemainingDigits = remaining;
                                _suggestedBankName = suggestedBank;
                              });
                            },
                            validator: (value) {
                              final raw = value?.trim() ?? '';
                              if (raw.isEmpty) return null;
                              if (!IbanHelper.isValidTurkishIban(raw)) {
                                return 'Geçersiz IBAN. TR ile başlayan 26 haneli geçerli bir IBAN girin.';
                              }
                              return null;
                            },
                          ),
                          if (_ibanStatus != IbanValidationStatus.empty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            _IbanLiveFeedbackRow(
                              status: _ibanStatus,
                              remainingDigits: _ibanRemainingDigits,
                              suggestedBankName: _suggestedBankName,
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _bankController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Banka Adı',
                              prefixIcon: Icon(Icons.account_balance_rounded),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _holderController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Hesap Sahibi Adı',
                              prefixIcon: Icon(Icons.badge_outlined),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _isSaving ? null : _saveProfile,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: const Text('Kaydet'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: AnimatedBuilder(
                    animation: widget.themeController,
                    builder: (context, _) => SwitchListTile(
                      secondary: Icon(
                        widget.themeController.isDarkMode
                            ? Icons.dark_mode_outlined
                            : Icons.light_mode_outlined,
                      ),
                      title: const Text('Karanlık Mod'),
                      subtitle: Text(
                        widget.themeController.isDarkMode
                            ? 'Koyu tema aktif'
                            : 'Aydınlık tema aktif',
                      ),
                      value: widget.themeController.isDarkMode,
                      onChanged: widget.themeController.toggleDarkMode,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text(AppStrings.dataPrivacyTitle),
                    subtitle: const Text(AppStrings.dataPrivacySubtitle),
                    trailing: _isExporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _isExporting ? null : _exportMyData,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text(AppStrings.downloadMyData),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Çıkış Yap'),
                ),
              ],
            ),
    );
  }
}

class _IbanLiveFeedbackRow extends StatelessWidget {
  const _IbanLiveFeedbackRow({
    required this.status,
    required this.remainingDigits,
    this.suggestedBankName,
  });

  final IbanValidationStatus status;
  final int remainingDigits;
  final String? suggestedBankName;

  @override
  Widget build(BuildContext context) {
    final (color, icon, label) = switch (status) {
      IbanValidationStatus.valid => (
        AppTheme.positiveFor(context),
        Icons.check_circle_outline_rounded,
        AppStrings.ibanStatusValid,
      ),
      IbanValidationStatus.invalidCheckDigit => (
        AppTheme.negativeFor(context),
        Icons.error_outline_rounded,
        AppStrings.ibanStatusInvalidCheckDigit,
      ),
      IbanValidationStatus.invalidFormat => (
        AppTheme.negativeFor(context),
        Icons.error_outline_rounded,
        AppStrings.ibanStatusInvalidFormat,
      ),
      IbanValidationStatus.incomplete => (
        AppTheme.pendingFor(context),
        Icons.info_outline_rounded,
        AppStrings.ibanStatusIncomplete(remainingDigits),
      ),
      IbanValidationStatus.empty => (
        AppTheme.neutralFor(context),
        Icons.info_outline_rounded,
        '',
      ),
    };

    final hasBankSuggestion =
        status == IbanValidationStatus.valid &&
        suggestedBankName != null &&
        suggestedBankName!.isNotEmpty;

    return Semantics(
      liveRegion: true,
      label: hasBankSuggestion
          ? '$label. ${AppStrings.ibanSuggestedBank(suggestedBankName!)}'
          : label,
      child: Container(
        key: const ValueKey('iban-live-feedback'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: AppRadii.buttonBorder,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: AppSpacing.xs + 2),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: color, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (hasBankSuggestion)
              Text(
                '• ${AppStrings.ibanSuggestedBank(suggestedBankName!)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
