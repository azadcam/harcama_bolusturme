import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/shared_group.dart';
import '../services/formatters.dart';
import '../services/stats_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_widgets.dart';

class SharedStatsScreen extends StatelessWidget {
  const SharedStatsScreen({
    super.key,
    required this.data,
    required this.currentUserId,
  });

  final SharedGroupDetailData data;
  final String? currentUserId;

  static const List<Color> _palette = [
    Color(0xFF0F766E),
    Color(0xFF1D4ED8),
    Color(0xFFD97706),
    Color(0xFFDC2626),
    Color(0xFF7C3AED),
    Color(0xFF15803D),
  ];

  @override
  Widget build(BuildContext context) {
    final stats = StatsCalculator.calculateShared(
      members: data.members,
      expenses: data.expenses,
      splits: data.splits,
      currentUserId: currentUserId,
    );
    final theme = Theme.of(context);

    if (stats.expenseCount == 0) {
      return const FintechEmptyState(
        icon: Icons.pie_chart_outline_rounded,
        title: 'Henüz istatistik yok',
        subtitle:
            'Harcama eklendiğinde kategori dağılımı, kişi bazlı ödemeler '
            've aylık payınız burada gösterilir.',
      );
    }

    final maxPaid = stats.memberPaymentStats.fold<double>(
      0,
      (maxVal, item) => math.max(maxVal, item.totalPaid),
    );
    final maxY = maxPaid <= 0 ? 100.0 : maxPaid * 1.2;
    final interval = math.max(1.0, maxY / 4);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        Card(
          color: theme.colorScheme.primary.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: Colors.white,
                  child: const Icon(Icons.person_outline_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bu Ay Kendi Toplam Payın'),
                      const SizedBox(height: 2),
                      Text(
                        formatCurrency(stats.currentUserMonthlyShare),
                        style: AppTheme.tabularStyle(
                          theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Toplam Harcama', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        formatCurrency(stats.totalExpense),
                        style: AppTheme.tabularStyle(
                          theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Harcama Sayısı', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        '${stats.expenseCount}',
                        style: AppTheme.tabularStyle(
                          theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kategori Dağılımı',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 190,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 42,
                      sections: [
                        for (var i = 0; i < stats.categoryStats.length; i++)
                          PieChartSectionData(
                            color: _palette[i % _palette.length],
                            value: stats.categoryStats[i].amount,
                            radius: 52,
                            title:
                                '${stats.categoryStats[i].percentage.toStringAsFixed(0)}%',
                            titleStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < stats.categoryStats.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _palette[i % _palette.length],
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(stats.categoryStats[i].category)),
                        Text(
                          '${formatCurrency(stats.categoryStats[i].amount)} '
                          '(%${stats.categoryStats[i].percentage.toStringAsFixed(1)})',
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
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kişi Bazlı Ödemeler',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 220,
                  child: BarChart(
                    BarChartData(
                      maxY: maxY,
                      alignment: BarChartAlignment.spaceAround,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: interval,
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 52,
                            interval: interval,
                            getTitlesWidget: (value, meta) {
                              if (value > maxY * 0.99) {
                                return const SizedBox.shrink();
                              }
                              return Text(
                                value.toStringAsFixed(0),
                                style: const TextStyle(fontSize: 11),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            getTitlesWidget: (value, meta) {
                              final idx = value.toInt();
                              if (idx < 0 ||
                                  idx >= stats.memberPaymentStats.length) {
                                return const SizedBox.shrink();
                              }
                              final name = stats
                                  .memberPaymentStats[idx]
                                  .member
                                  .displayName;
                              final short = name.length > 9
                                  ? '${name.substring(0, 8)}…'
                                  : name;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  short,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (
                          var i = 0;
                          i < stats.memberPaymentStats.length;
                          i++
                        )
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: stats.memberPaymentStats[i].totalPaid,
                                color: _palette[i % _palette.length],
                                width: 22,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
