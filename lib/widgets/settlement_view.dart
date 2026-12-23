import 'package:material_ui/material_ui.dart';

import '../services/debt_simplifier.dart';
import '../services/formatters.dart';

class SettlementView extends StatelessWidget {
  const SettlementView({super.key, required this.summary, this.onSettle});

  final DebtSummary summary;
  final Future<void> Function(DebtTransfer transfer)? onSettle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balanceEntries = summary.netBalances.entries.toList();

    if (balanceEntries.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Hesaplaşma için gruba en az bir üye ekleyin.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Kişi Bazlı Net Bakiyeler',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < balanceEntries.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _BalanceTile(
                  name: balanceEntries[i].key.name,
                  balance: balanceEntries[i].value,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Önerilen Transferler',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (summary.transfers.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 48,
                    color: Colors.green.shade700,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tüm hesaplar dengede!',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Bekleyen borç transferi bulunmuyor.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          ...summary.transfers.map(
            (transfer) => _TransferCard(transfer: transfer, onSettle: onSettle),
          ),
      ],
    );
  }
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({required this.name, required this.balance});

  final String name;
  final double balance;

  @override
  Widget build(BuildContext context) {
    final isCreditor = balance > 0.005;
    final isDebtor = balance < -0.005;

    final Color color;
    final String statusLabel;
    final IconData icon;

    if (isCreditor) {
      color = Colors.green.shade700;
      statusLabel = 'Alacaklı';
      icon = Icons.arrow_downward_rounded;
    } else if (isDebtor) {
      color = Colors.red.shade700;
      statusLabel = 'Borçlu';
      icon = Icons.arrow_upward_rounded;
    } else {
      color = Colors.grey.shade600;
      statusLabel = 'Dengede';
      icon = Icons.balance_rounded;
    }

    final prefix = isCreditor ? '+' : '';

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.14),
        foregroundColor: color,
        child: Icon(icon, size: 20),
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(statusLabel, style: TextStyle(color: color)),
      trailing: Text(
        '$prefix${formatCurrency(balance)}',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }
}

class _TransferCard extends StatelessWidget {
  const _TransferCard({required this.transfer, this.onSettle});

  final DebtTransfer transfer;
  final Future<void> Function(DebtTransfer transfer)? onSettle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              child: const Icon(Icons.swap_horiz_rounded),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${transfer.fromMember.name} → ${transfer.toMember.name}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatCurrency(transfer.amount),
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            if (onSettle != null)
              FilledButton.tonal(
                onPressed: () => onSettle!(transfer),
                child: const Text('Ödendi'),
              ),
          ],
        ),
      ),
    );
  }
}
