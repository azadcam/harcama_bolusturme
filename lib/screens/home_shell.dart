import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../data/ortak_repository.dart';
import '../models/shared_group.dart';
import '../services/expense_preferences_service.dart';
import '../services/pending_approvals_calculator.dart';
import '../services/theme_controller.dart';
import 'activity_feed_screen.dart';
import 'friends_screen.dart';
import 'profile_screen.dart';
import 'shared_add_expense_screen.dart';
import 'shared_group_detail_screen.dart';
import 'shared_groups_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repository,
    required this.themeController,
    required this.onSignedOut,
  });

  final OrtakRepository repository;
  final ThemeController themeController;
  final VoidCallback onSignedOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;
  int _refreshTick = 0;
  int _pendingApprovalsCount = 0;

  @override
  void initState() {
    super.initState();
    _refreshPendingCount();
  }

  Future<void> _refreshPendingCount() async {
    try {
      final groups = await widget.repository.getGroupsWithDetails(
        includeArchived: true,
      );
      if (!mounted) return;
      final summary = PendingApprovalsCalculator.summarize(
        groups: groups,
        currentUserId: widget.repository.currentUserId,
      );
      _updatePendingCount(summary.totalCount);
    } on OrtakException {
      // İlk yüklemede hata olursa ilgili ekran kendi hata durumunu gösterir.
    }
  }

  void _updatePendingCount(int count) {
    if (!mounted || _pendingApprovalsCount == count) return;
    setState(() => _pendingApprovalsCount = count);
  }

  Future<void> _onQuickAddPressed() async {
    try {
      final groups = await widget.repository.getGroupsWithDetails(
        includeArchived: false,
      );
      if (!mounted) return;
      if (groups.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Harcama eklemek için önce bir grup oluşturun.'),
          ),
        );
        return;
      }

      final lastGroupId = await ExpensePreferencesService.getLastGroupId();
      final lastCategory = await ExpensePreferencesService.getLastCategory();
      if (!mounted) return;

      final orderedGroups = List<SharedGroupDetailData>.from(groups);
      if (lastGroupId != null) {
        orderedGroups.sort((a, b) {
          final aLast = a.group.id == lastGroupId ? 0 : 1;
          final bLast = b.group.id == lastGroupId ? 0 : 1;
          return aLast.compareTo(bLast);
        });
      }

      SharedGroupDetailData? chosen;
      if (orderedGroups.length == 1) {
        chosen = orderedGroups.first;
      } else {
        chosen = await showModalBottomSheet<SharedGroupDetailData>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Hangi gruba harcama eklensin?',
                    style: Theme.of(sheetContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                ...orderedGroups.map((g) {
                  final isLast = g.group.id == lastGroupId;
                  return ListTile(
                    leading: Icon(
                      isLast ? Icons.history_rounded : Icons.groups_rounded,
                    ),
                    title: Text(g.group.name),
                    subtitle: Text(
                      isLast
                          ? '${AppStrings.lastUsedGroup} • ${g.members.where((m) => m.isActive).length} üye'
                          : '${g.members.where((m) => m.isActive).length} üye',
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(g),
                  );
                }),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      }

      if (chosen == null || !mounted) return;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SharedAddExpenseScreen(
            group: chosen!.group,
            members: chosen.members,
            repository: widget.repository,
            autofocusAmount: true,
            initialCategory: lastCategory,
          ),
        ),
      );
      if (saved == true && mounted) {
        setState(() => _refreshTick++);
        _refreshPendingCount();
      }
    } on OrtakException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _openCreatedGroup(SharedGroup group) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SharedGroupDetailScreen(
          initialGroup: group,
          repository: widget.repository,
        ),
      ),
    );
    setState(() {
      _currentIndex = 0;
      _refreshTick++;
    });
    _refreshPendingCount();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final body = switch (_currentIndex) {
      0 => SharedGroupsScreen(
        key: ValueKey('groups-$_refreshTick'),
        repository: widget.repository,
        onOpenPendingApprovals: () => setState(() => _currentIndex = 1),
        onPendingCountChanged: _updatePendingCount,
      ),
      1 => ActivityFeedScreen(
        key: ValueKey('activity-$_refreshTick'),
        repository: widget.repository,
        onPendingCountChanged: _updatePendingCount,
      ),
      2 => FriendsScreen(
        key: ValueKey('friends-$_refreshTick'),
        repository: widget.repository,
        onGroupCreated: _openCreatedGroup,
      ),
      _ => ProfileScreen(
        repository: widget.repository,
        themeController: widget.themeController,
        onSignedOut: widget.onSignedOut,
      ),
    };

    return Scaffold(
      body: body,
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              top: BorderSide(color: Theme.of(context).dividerTheme.color!),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                child: _NavItem(
                  icon: Icons.groups_outlined,
                  selectedIcon: Icons.groups_rounded,
                  label: 'Gruplar',
                  selected: _currentIndex == 0,
                  onTap: () => setState(() => _currentIndex = 0),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.timeline_outlined,
                  selectedIcon: Icons.timeline_rounded,
                  label: AppStrings.navFeed,
                  badgeCount: _pendingApprovalsCount,
                  selected: _currentIndex == 1,
                  onTap: () => setState(() => _currentIndex = 1),
                ),
              ),
              Semantics(
                button: true,
                label: 'Hızlı Harcama Ekle',
                child: Tooltip(
                  message: 'Hızlı Harcama Ekle',
                  child: InkWell(
                    onTap: _onQuickAddPressed,
                    borderRadius: BorderRadius.circular(18),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: colorScheme.onPrimary,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.people_outline_rounded,
                  selectedIcon: Icons.people_rounded,
                  label: 'Arkadaşlar',
                  selected: _currentIndex == 2,
                  onTap: () => setState(() => _currentIndex = 2),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.person_outline_rounded,
                  selectedIcon: Icons.person_rounded,
                  label: 'Profil',
                  selected: _currentIndex == 3,
                  onTap: () => setState(() => _currentIndex = 3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final iconWidget = Icon(
      selected ? selectedIcon : icon,
      color: color,
      size: 22,
    );
    final semanticLabel = badgeCount > 0 ? '$label ($badgeCount)' : label;

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                badgeCount > 0
                    ? Badge(
                        label: Text(badgeCount > 99 ? '99+' : '$badgeCount'),
                        child: iconWidget,
                      )
                    : Badge(isLabelVisible: false, child: iconWidget),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
