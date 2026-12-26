import 'package:material_ui/material_ui.dart';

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

class MemberAvatarStack extends StatelessWidget {
  const MemberAvatarStack({super.key, required this.names, this.maxShown = 4});

  final List<String> names;
  final int maxShown;

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return const SizedBox.shrink();
    final avatarPalette = context.appColors.avatarPalette;
    final onAccent = context.appColors.onAccent;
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
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: avatarPalette[i % avatarPalette.length],
                  child: Text(
                    _initials(visible[i]),
                    style: TextStyle(
                      fontSize: 10,
                      color: onAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * 18.0,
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
            ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
