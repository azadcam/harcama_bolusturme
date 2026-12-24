import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ortak_repository.dart';
import '../models/activity_log.dart';
import '../services/formatters.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';

class ActivityFeedScreen extends StatefulWidget {
  const ActivityFeedScreen({super.key, required this.repository});

  final OrtakRepository repository;

  @override
  State<ActivityFeedScreen> createState() => _ActivityFeedScreenState();
}

class _ActivityFeedScreenState extends State<ActivityFeedScreen> {
  static final DateFormat _timestampFormat = DateFormat('dd.MM.yyyy HH:mm');

  List<ActivityLog> _logs = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    try {
      final logs = await widget.repository.getAllActivityLogs();
      if (!mounted) return;
      setState(() {
        _logs = logs;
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

  IconData _iconFor(String actionType) {
    return switch (actionType) {
      'expense_added' => Icons.receipt_long_outlined,
      'expense_deleted' => Icons.delete_outline_rounded,
      'member_joined' => Icons.person_add_alt_1_outlined,
      'settlement_requested' => Icons.hourglass_top_rounded,
      'settlement_approved' => Icons.check_circle_outline_rounded,
      'settlement_rejected' => Icons.cancel_outlined,
      'group_created' => Icons.groups_outlined,
      'group_archived' => Icons.archive_outlined,
      _ => Icons.notifications_none_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Akış')),
      body: _isLoading
          ? const FintechSkeletonList()
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        setState(() => _isLoading = true);
                        _loadLogs();
                      },
                      child: const Text('Tekrar Dene'),
                    ),
                  ],
                ),
              ),
            )
          : _logs.isEmpty
          ? const FintechEmptyState(
              icon: Icons.timeline_rounded,
              title: 'Henüz hareket yok',
              subtitle:
                  'Gruplara eklenen harcamalar, katılımlar ve ödeme onayları '
                  'kronolojik olarak burada listelenir.',
            )
          : RefreshIndicator(
              onRefresh: _loadLogs,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                itemCount: _logs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final log = _logs[index];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        foregroundColor: colorScheme.primary,
                        child: Icon(_iconFor(log.actionType), size: 20),
                      ),
                      title: Text(
                        log.description,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(_timestampFormat.format(log.createdAt)),
                      trailing: log.amount == null
                          ? null
                          : Text(
                              formatCurrency(log.amount!),
                              style: AppTheme.tabularStyle(
                                TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
