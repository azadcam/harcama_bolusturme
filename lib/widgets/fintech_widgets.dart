import 'package:material_ui/material_ui.dart';

import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/member_display_helper.dart';
import '../theme/app_theme.dart';
import 'ortak_state_views.dart';

class FintechSkeletonList extends StatelessWidget {
  const FintechSkeletonList({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return OrtakSkeletonLoader(itemCount: itemCount);
  }
}

class FintechEmptyState extends StatelessWidget {
  const FintechEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return OrtakEmptyState(
      icon: icon,
      title: title,
      subtitle: subtitle,
      action: action,
    );
  }
}

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.name,
    required this.colorIndex,
    this.radius = 14,
    this.fontSize,
  });

  final String name;
  final int colorIndex;
  final double radius;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final palette = context.appColors.avatarPalette;
    final onAccent = context.appColors.onAccent;
    final safeIdx = palette.isEmpty ? 0 : colorIndex % palette.length;
    final bgColor = palette.isEmpty
        ? Theme.of(context).colorScheme.primary
        : palette[safeIdx];

    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      child: Text(
        MemberDisplayHelper.initials(name),
        style: TextStyle(
          fontSize: fontSize ?? (radius * 0.78),
          color: onAccent,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class MemberAvatarStack extends StatelessWidget {
  const MemberAvatarStack({
    super.key,
    this.names = const [],
    this.members,
    this.currentUserId,
    this.profiles,
    this.maxShown = 4,
  });

  final List<String> names;
  final List<SharedGroupMember>? members;
  final String? currentUserId;
  final Map<String, UserProfile>? profiles;
  final int maxShown;

  @override
  Widget build(BuildContext context) {
    final avatarPalette = context.appColors.avatarPalette;
    final memberList = members;

    if (memberList != null && memberList.isNotEmpty) {
      final colorMap = MemberDisplayHelper.assignColorIndices(
        members: memberList,
        paletteLength: avatarPalette.length,
      );
      final labelMap = MemberDisplayHelper.buildLabels(
        members: memberList,
        currentUserId: currentUserId,
        profiles: profiles,
      );
      final visible = memberList.take(maxShown).toList();
      final extra = memberList.length - visible.length;
      final totalItems = visible.length + (extra > 0 ? 1 : 0);
      final semanticNames = memberList
          .map((m) => labelMap[m.id] ?? m.displayName)
          .join(', ');

      return Semantics(
        label: 'Üyeler: $semanticNames',
        child: SizedBox(
          height: 28,
          width: (totalItems - 1) * 18.0 + 28.0,
          child: Stack(
            children: [
              for (var i = 0; i < visible.length; i++)
                Positioned(
                  left: i * 18.0,
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    child: MemberAvatar(
                      key: ValueKey('avatar-${visible[i].id}'),
                      name: MemberDisplayHelper.fullNameFor(
                        visible[i],
                        profiles: profiles,
                      ),
                      colorIndex: colorMap[visible[i].id] ?? 0,
                      radius: 12,
                      fontSize: 10,
                    ),
                  ),
                ),
              if (extra > 0)
                _buildOverflowAvatar(context, visible.length, extra),
            ],
          ),
        ),
      );
    }

    if (names.isEmpty) return const SizedBox.shrink();
    final visible = names.take(maxShown).toList();
    final extra = names.length - visible.length;
    final totalItems = visible.length + (extra > 0 ? 1 : 0);

    return SizedBox(
      height: 28,
      width: (totalItems - 1) * 18.0 + 28.0,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * 18.0,
              child: CircleAvatar(
                radius: 14,
                backgroundColor: Theme.of(context).colorScheme.surface,
                child: MemberAvatar(
                  name: visible[i],
                  colorIndex: i,
                  radius: 12,
                  fontSize: 10,
                ),
              ),
            ),
          if (extra > 0) _buildOverflowAvatar(context, visible.length, extra),
        ],
      ),
    );
  }

  Widget _buildOverflowAvatar(BuildContext context, int index, int extra) {
    return Positioned(
      left: index * 18.0,
      child: CircleAvatar(
        radius: 14,
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: CircleAvatar(
          radius: 12,
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          child: Text(
            '+$extra',
            style: TextStyle(
              fontSize: 9,
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
