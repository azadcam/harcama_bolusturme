import 'package:material_ui/material_ui.dart';

import '../data/ortak_repository.dart';
import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../widgets/fintech_widgets.dart';
import '../widgets/ortak_error_view.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.repository,
    required this.onGroupCreated,
  });

  final OrtakRepository repository;
  final void Function(SharedGroup group) onGroupCreated;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _searchController = TextEditingController();
  List<Friendship> _friends = const [];
  final Set<String> _selectedFriendIds = {};
  PublicUserLookup? _searchResult;
  bool _isLoading = true;
  bool _isSearching = false;
  String? _searchError;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await widget.repository.getFriends();
      if (!mounted) return;
      setState(() {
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
          _searchError = 'Bu ID ile eşleşen bir kullanıcı bulunamadı.';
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

  Future<void> _addFriend(PublicUserLookup lookup) async {
    try {
      await widget.repository.addFriendByUserId(lookup.id);
      if (!mounted) return;
      _searchController.clear();
      setState(() => _searchResult = null);
      _showSnack('${lookup.fullName} arkadaş listenize eklendi.');
      await _loadFriends();
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _removeFriend(Friendship friend) async {
    try {
      await widget.repository.removeFriend(friend.id);
      if (!mounted) return;
      await _loadFriends();
      if (!mounted) return;
      _showSnack('${friend.fullName} arkadaş listesinden çıkarıldı.');
    } on OrtakException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    }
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
      widget.onGroupCreated(group);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Arkadaşlar')),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null
          ? OrtakErrorView(
              message: _errorMessage!,
              onRetry: () {
                setState(() => _isLoading = true);
                _loadFriends();
              },
            )
          : RefreshIndicator(
              onRefresh: _loadFriends,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'ID ile Arkadaş Ekle',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: const InputDecoration(
                                    hintText: 'Örn. ORT-2002',
                                    prefixIcon: Icon(Icons.search_rounded),
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _searchUser(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _isSearching ? null : _searchUser,
                                child: _isSearching
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Ara'),
                              ),
                            ],
                          ),
                          if (_searchError != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _searchError!,
                              style: TextStyle(
                                color: colorScheme.error,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (_searchResult != null) ...[
                            const SizedBox(height: 12),
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              tileColor: colorScheme.primary.withValues(
                                alpha: 0.08,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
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
                                onPressed: () => _addFriend(_searchResult!),
                                child: const Text('Ekle'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Arkadaş Listesi (${_friends.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_selectedFriendIds.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            setState(() => _selectedFriendIds.clear());
                          },
                          child: const Text('Temizle'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_friends.isEmpty)
                    const FintechEmptyState(
                      icon: Icons.people_outline_rounded,
                      title: 'Henüz arkadaşınız yok',
                      subtitle:
                          'Yukarıdan kullanıcı ID’si arayarak arkadaşlarınızı '
                          'ekleyebilir ve tek tıkla grup başlatabilirsiniz.',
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
                                  onTap: () {
                                    setState(() {
                                      if (isSelected) {
                                        _selectedFriendIds.remove(
                                          friend.friendId,
                                        );
                                      } else {
                                        _selectedFriendIds.add(friend.friendId);
                                      }
                                    });
                                  },
                                  trailing: IconButton(
                                    tooltip: 'Arkadaşı çıkar',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _removeFriend(friend),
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
      bottomNavigationBar: _selectedFriendIds.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _startGroupWithSelected,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text(
                    'Seçilenlerle Grup Başlat (${_selectedFriendIds.length})',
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
          child: const Text('Vazgeç'),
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
