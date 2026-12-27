import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/recent_people_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';

class AddPersonScreen extends StatefulWidget {
  const AddPersonScreen({
    super.key,
    required this.repository,
    this.onGroupCreated,
    this.targetGroupId,
    this.existingMemberUserIds = const {},
    this.onPersonAddedToGroup,
    this.onShareInvite,
  });

  final OrtakRepository repository;
  final void Function(SharedGroup group)? onGroupCreated;
  final String? targetGroupId;
  final Set<String> existingMemberUserIds;
  final Future<void> Function()? onPersonAddedToGroup;
  final Future<void> Function(String text)? onShareInvite;

  @override
  State<AddPersonScreen> createState() => _AddPersonScreenState();
}

class _AddPersonScreenState extends State<AddPersonScreen> {
  final _searchController = TextEditingController();
  UserProfile? _myProfile;
  List<RecentCollaborator> _recentPeople = const [];
  List<Friendship> _friends = const [];
  late Set<String> _existingGroupUserIds;
  final Set<String> _selectedFriendIds = {};
  PublicUserLookup? _searchResult;
  bool _isLoading = true;
  bool _isSearching = false;
  String? _searchError;
  String? _errorMessage;

  bool get _isGroupAddMode => widget.targetGroupId != null;

  @override
  void initState() {
    super.initState();
    _existingGroupUserIds = Set<String>.from(widget.existingMemberUserIds);
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait<dynamic>([
        widget.repository.getMyProfile(),
        widget.repository.getGroupsWithDetails(includeArchived: true),
        widget.repository.getFriends(),
      ]);
      if (!mounted) return;
      final profile = results[0] as UserProfile?;
      final groups = results[1] as List<SharedGroupDetailData>;
      final friends = results[2] as List<Friendship>;
      final recent = RecentPeopleHelper.extract(
        groups: groups,
        currentUserId: widget.repository.currentUserId,
      );
      setState(() {
        _myProfile = profile;
        _recentPeople = recent;
        _friends = friends;
        _selectedFriendIds.removeWhere(
          (id) => !friends.any((f) => f.friendId == id),
        );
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

  Future<void> _searchUser() async {
    final code = _searchController.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _isSearching = true;
      _searchError = null;
      _searchResult = null;
    });
    try {
      final result = await widget.repository.searchUserByCode(code);
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _searchError = AppStrings.userCodeNotFound;
        });
      } else {
        setState(() => _searchResult = result);
      }
    } on OrtakException catch (e) {
      if (!mounted) return;
      setState(() => _searchError = e.message);
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  Future<void> _addPerson(String userId, String displayName) async {
    try {
      if (_isGroupAddMode) {
        await widget.repository.addGroupMember(
          groupId: widget.targetGroupId!,
          draft: GroupMemberDraft(userId: userId, displayName: displayName),
        );
        if (!mounted) return;
        setState(() {
          _existingGroupUserIds.add(userId);
          _searchResult = null;
          _searchController.clear();
        });
        await widget.onPersonAddedToGroup?.call();
        if (!mounted) return;
        _showSnack('$displayName gruba eklendi.');
        return;
      }

      await widget.repository.addFriendByUserId(userId);
      if (!mounted) return;
      _searchController.clear();
      setState(() => _searchResult = null);
      _showSnack('$displayName kişilerinize eklendi.');
      await _loadData();
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _removeFriend(Friendship friend) async {
    try {
      await widget.repository.removeFriend(friend.id);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      _showSnack('${friend.fullName} kişilerinizden çıkarıldı.');
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _copyUserCode() async {
    final code = _myProfile?.userCode;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    _showSnack('$code panoya kopyalandı.');
  }

  Future<void> _shareInvite() async {
    final profile = _myProfile;
    if (profile == null) return;
    final text = AppStrings.inviteShareText(profile.fullName, profile.userCode);
    final customShare = widget.onShareInvite;
    if (customShare != null) {
      await customShare(text);
      return;
    }
    await SharePlus.instance.share(
      ShareParams(text: text, subject: AppStrings.addPersonTitle),
    );
  }

  Future<void> _startGroupWithSelected() async {
    final selected = _friends
        .where((f) => _selectedFriendIds.contains(f.friendId))
        .toList();
    if (selected.isEmpty) return;

    final groupName = await showDialog<String>(
      context: context,
      builder: (_) => const _QuickGroupNameDialog(),
    );
    if (groupName == null || groupName.trim().isEmpty || !mounted) return;

    try {
      final group = await widget.repository.createGroup(
        name: groupName.trim(),
        initialMembers: selected
            .map(
              (f) =>
                  GroupMemberDraft(userId: f.friendId, displayName: f.fullName),
            )
            .toList(),
      );
      if (!mounted) return;
      setState(() => _selectedFriendIds.clear());
      final callback = widget.onGroupCreated;
      if (callback != null) {
        callback(group);
      } else {
        Navigator.of(context).pop(group);
      }
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  bool _isAlreadyFriend(String userId) =>
      _friends.any((f) => f.friendId == userId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.addPersonTitle)),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null
          ? OrtakErrorView(
              message: _errorMessage!,
              onRetry: () {
                setState(() => _isLoading = true);
                _loadData();
              },
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  // 1. Son çalışılan kişiler (en üstte)
                  Text(
                    AppStrings.recentPeopleTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_recentPeople.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          AppStrings.recentPeopleEmpty,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < _recentPeople.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            Builder(
                              builder: (context) {
                                final person = _recentPeople[i];
                                final alreadyAdded = _isGroupAddMode
                                    ? _existingGroupUserIds.contains(
                                        person.userId,
                                      )
                                    : _isAlreadyFriend(person.userId);
                                final subtitleParts = <String>[
                                  if (person.userCode.isNotEmpty)
                                    person.userCode,
                                  if (person.sharedGroupNames.isNotEmpty)
                                    person.sharedGroupNames.join(', '),
                                ];
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.14),
                                    foregroundColor: colorScheme.primary,
                                    child: Text(
                                      person.displayName.isNotEmpty
                                          ? person.displayName[0].toUpperCase()
                                          : '?',
                                    ),
                                  ),
                                  title: Text(
                                    person.displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: subtitleParts.isEmpty
                                      ? null
                                      : Text(subtitleParts.join(' • ')),
                                  trailing: alreadyAdded
                                      ? Chip(
                                          label: Text(
                                            _isGroupAddMode
                                                ? AppStrings.inGroupTag
                                                : AppStrings.addedTag,
                                          ),
                                        )
                                      : FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(48, 48),
                                          ),
                                          onPressed: () => _addPerson(
                                            person.userId,
                                            person.displayName,
                                          ),
                                          child: Text(
                                            _isGroupAddMode
                                                ? AppStrings.addToGroupButton
                                                : AppStrings.addButton,
                                          ),
                                        ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.lg),

                  // 2. Kullanıcı kodu ile ekle
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            AppStrings.addByUserCodeTitle,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: const InputDecoration(
                                    labelText: AppStrings.userCodeLabel,
                                    hintText: AppStrings.userCodeHint,
                                    prefixIcon: Icon(Icons.search_rounded),
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _searchUser(),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: _isSearching ? null : _searchUser,
                                child: _isSearching
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(AppStrings.searchButton),
                              ),
                            ],
                          ),
                          if (_searchError != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              _searchError!,
                              style: TextStyle(
                                color: colorScheme.error,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (_searchResult != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                              tileColor: colorScheme.primary.withValues(
                                alpha: 0.08,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadii.buttonBorder,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                child: Text(
                                  _searchResult!.fullName.isNotEmpty
                                      ? _searchResult!.fullName[0].toUpperCase()
                                      : '?',
                                ),
                              ),
                              title: Text(
                                _searchResult!.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(_searchResult!.userCode),
                              trailing: FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () => _addPerson(
                                  _searchResult!.id,
                                  _searchResult!.fullName,
                                ),
                                child: Text(
                                  _isGroupAddMode
                                      ? AppStrings.addToGroupButton
                                      : AppStrings.addButton,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // 3. QR kod ve paylaşılabilir davet linki/metni
                  if (_myProfile != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          children: [
                            Text(
                              AppStrings.qrAndInviteTitle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: context.appColors.qrBackground,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: colorScheme.outlineVariant,
                                ),
                              ),
                              child: QrImageView(
                                data: _myProfile!.userCode,
                                version: QrVersions.auto,
                                size: 132,
                                backgroundColor: context.appColors.qrBackground,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SelectableText(
                                  _myProfile!.userCode,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                IconButton.filledTonal(
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  tooltip: AppStrings.copyUserCodeTooltip,
                                  onPressed: _copyUserCode,
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 18,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              AppStrings.shareUserCodeHint,
                              style: theme.textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: _shareInvite,
                                icon: const Icon(Icons.share_rounded, size: 18),
                                label: const Text(AppStrings.shareInviteButton),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],

                  // 4. Kayıtlı kişiler
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${AppStrings.savedPeopleTitle} (${_friends.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!_isGroupAddMode && _selectedFriendIds.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            setState(() => _selectedFriendIds.clear());
                          },
                          child: const Text('Temizle'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_friends.isEmpty)
                    const FintechEmptyState(
                      icon: Icons.person_add_alt_1_outlined,
                      title: AppStrings.savedPeopleEmptyTitle,
                      subtitle: AppStrings.savedPeopleEmptySubtitle,
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < _friends.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            Builder(
                              builder: (context) {
                                final friend = _friends[i];
                                final isSelected = _selectedFriendIds.contains(
                                  friend.friendId,
                                );
                                final alreadyInGroup = _existingGroupUserIds
                                    .contains(friend.friendId);
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.primary.withValues(
                                            alpha: 0.14,
                                          ),
                                    foregroundColor: isSelected
                                        ? colorScheme.onPrimary
                                        : colorScheme.primary,
                                    child: Icon(
                                      isSelected
                                          ? Icons.check_rounded
                                          : Icons.person_outline_rounded,
                                    ),
                                  ),
                                  title: Text(
                                    friend.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(friend.userCode),
                                  onTap: _isGroupAddMode
                                      ? null
                                      : () {
                                          setState(() {
                                            if (isSelected) {
                                              _selectedFriendIds.remove(
                                                friend.friendId,
                                              );
                                            } else {
                                              _selectedFriendIds.add(
                                                friend.friendId,
                                              );
                                            }
                                          });
                                        },
                                  trailing: _isGroupAddMode
                                      ? (alreadyInGroup
                                            ? const Chip(
                                                label: Text(
                                                  AppStrings.inGroupTag,
                                                ),
                                              )
                                            : FilledButton.tonal(
                                                style: FilledButton.styleFrom(
                                                  minimumSize: const Size(
                                                    48,
                                                    48,
                                                  ),
                                                ),
                                                onPressed: () => _addPerson(
                                                  friend.friendId,
                                                  friend.fullName,
                                                ),
                                                child: const Text(
                                                  AppStrings.addToGroupButton,
                                                ),
                                              ))
                                      : IconButton(
                                          style: IconButton.styleFrom(
                                            minimumSize: const Size(48, 48),
                                          ),
                                          tooltip:
                                              AppStrings.removePersonTooltip,
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
                                          onPressed: () =>
                                              _removeFriend(friend),
                                        ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: _isGroupAddMode || _selectedFriendIds.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _startGroupWithSelected,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text(
                    AppStrings.startGroupWithSelected(
                      _selectedFriendIds.length,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _QuickGroupNameDialog extends StatefulWidget {
  const _QuickGroupNameDialog();

  @override
  State<_QuickGroupNameDialog> createState() => _QuickGroupNameDialogState();
}

class _QuickGroupNameDialogState extends State<_QuickGroupNameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni Grup Başlat'),
      content: TextField(
        controller: _controller,
        textCapitalization: TextCapitalization.sentences,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Grup Adı',
          hintText: 'Örn. Hafta Sonu Tatili',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(text);
          },
          child: const Text('Oluştur'),
        ),
      ],
    );
  }
}
