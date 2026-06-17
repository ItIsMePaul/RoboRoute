import 'package:flutter/material.dart';

import '../../app/robo_route_controller.dart';
import '../../shared/widgets/app_panel.dart';
import '../run_history/run_display_helpers.dart';
import '../scenarios/scenario_models.dart';

class ComparisonScreen extends StatelessWidget {
  const ComparisonScreen({
    required this.controller,
    super.key,
  });

  final RoboRouteController controller;

  @override
  Widget build(BuildContext context) {
    final runs = _comparisonRuns();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(
            controller: controller,
            runs: runs,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: runs.length < 2
                ? _EmptyComparison(controller: controller)
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SelectedRunStrip(runs: runs),
                        const SizedBox(height: 12),
                        _WinnerStrip(runs: runs),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth < 1120) {
                              return Column(
                                children: [
                                  _MetricBars(runs: runs),
                                  const SizedBox(height: 12),
                                  _ConfigurationDifferences(runs: runs),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _MetricBars(runs: runs)),
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: 420,
                                  child: _ConfigurationDifferences(runs: runs),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _DetailedComparisonTable(runs: runs),
                        if (controller.lastExportPath != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            controller.lastExportPath!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<SavedRun> _comparisonRuns() {
    final selectedIds = controller.comparisonRunIds;
    if (selectedIds.isNotEmpty) {
      return controller.savedRuns
          .where((run) => selectedIds.contains(run.id) && isComparableRun(run))
          .take(4)
          .toList(growable: false);
    }
    return controller.savedRuns
        .where(isComparableRun)
        .take(4)
        .toList(growable: false);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.runs,
  });

  final RoboRouteController controller;
  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final hasSelection = controller.comparisonRunIds.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Run Comparison',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                runs.length < 2
                    ? 'Select 2 to 4 completed runs from Run History.'
                    : '${runs.length} completed runs loaded for analysis.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => controller.setSection(AppSection.runHistory),
          icon: const Icon(Icons.history_rounded),
          label: const Text('Run History'),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: runs.length < 2
              ? null
              : () {
                  controller.exportComparisonCsv(
                    runIds: runs.map((run) => run.id),
                  );
                },
          icon: const Icon(Icons.table_view_rounded),
          label: const Text('Export CSV'),
        ),
        if (hasSelection) ...[
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: controller.clearComparedRuns,
            icon: const Icon(Icons.close_rounded),
            label: const Text('Clear'),
          ),
        ],
      ],
    );
  }
}

class _EmptyComparison extends StatelessWidget {
  const _EmptyComparison({
    required this.controller,
  });

  final RoboRouteController controller;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      expandChild: true,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.compare_arrows_rounded, size: 42),
            const SizedBox(height: 12),
            Text(
              'No comparable runs yet',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Zero-tick or empty runs are excluded from comparison.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => controller.setSection(AppSection.runHistory),
              icon: const Icon(Icons.history_rounded),
              label: const Text('Open Run History'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedRunStrip extends StatelessWidget {
  const _SelectedRunStrip({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Selected runs',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          for (final run in runs) _RunChip(run: run),
        ],
      ),
    );
  }
}

class _RunChip extends StatelessWidget {
  const _RunChip({
    required this.run,
  });

  final SavedRun run;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.analytics_rounded, size: 15),
          const SizedBox(width: 7),
          Text(
            shortRunName(run),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _WinnerStrip extends StatelessWidget {
  const _WinnerStrip({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final specs = _winnerSpecs;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final spec in specs)
          SizedBox(
            width: 260,
            child: _WinnerCard(
              runs: runs,
              spec: spec,
            ),
          ),
      ],
    );
  }
}

class _WinnerCard extends StatelessWidget {
  const _WinnerCard({
    required this.runs,
    required this.spec,
  });

  final List<SavedRun> runs;
  final _WinnerSpec spec;

  @override
  Widget build(BuildContext context) {
    final bestRun = _bestRunForSpec(runs, spec);
    return AppPanel(
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: spec.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(spec.icon, color: spec.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spec.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  bestRun == null ? '-' : shortRunName(bestRun),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                Text(
                  bestRun == null ? 'No data' : spec.formatValue(bestRun),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricBars extends StatelessWidget {
  const _MetricBars({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Metric Comparison',
      child: Column(
        children: [
          for (final spec in _winnerSpecs) ...[
            _BarGroup(runs: runs, spec: spec),
            if (spec != _winnerSpecs.last) const Divider(height: 22),
          ],
        ],
      ),
    );
  }
}

class _BarGroup extends StatelessWidget {
  const _BarGroup({
    required this.runs,
    required this.spec,
  });

  final List<SavedRun> runs;
  final _WinnerSpec spec;

  @override
  Widget build(BuildContext context) {
    final values = [
      for (final run in runs)
        if (spec.valueOf(run) != null) spec.valueOf(run)!,
    ];
    final maxValue = values.isEmpty
        ? 1.0
        : values.reduce((a, b) => a > b ? a : b);
    final minValue = values.isEmpty
        ? 0.0
        : values.reduce((a, b) => a < b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          spec.label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 9),
        for (final run in runs)
          _RunBar(
            run: run,
            spec: spec,
            widthFactor: _barFactor(
              value: spec.valueOf(run),
              maxValue: maxValue,
              minValue: minValue,
              lowerIsBetter: spec.lowerIsBetter,
            ),
          ),
      ],
    );
  }

  double _barFactor({
    required double? value,
    required double maxValue,
    required double minValue,
    required bool lowerIsBetter,
  }) {
    if (value == null) {
      return 0;
    }
    if (maxValue == minValue) {
      return 1;
    }
    if (lowerIsBetter) {
      return (1 - ((value - minValue) / (maxValue - minValue)))
          .clamp(0.08, 1)
          .toDouble();
    }
    return (value / maxValue).clamp(0.08, 1).toDouble();
  }
}

class _RunBar extends StatelessWidget {
  const _RunBar({
    required this.run,
    required this.spec,
    required this.widthFactor,
  });

  final SavedRun run;
  final _WinnerSpec spec;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Text(
              shortRunName(run),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 8,
                color: Colors.white.withValues(alpha: 0.08),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: widthFactor,
                  child: Container(color: spec.color),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(
              spec.formatValue(run),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfigurationDifferences extends StatelessWidget {
  const _ConfigurationDifferences({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final rows = [
      _ConfigRow('Status', (run) => savedRunStatusLabel(run)),
      _ConfigRow('Saved', (run) => formatRunDate(run.finishedAt)),
      _ConfigRow('Duration', (run) => formatRunDuration(run.durationTicks)),
      _ConfigRow('Robots', (run) => '${run.robotCount}'),
      _ConfigRow('Chargers', (run) => '${run.chargerCount}'),
      _ConfigRow('Seed', (run) => '${run.seed}'),
    ];

    return AppPanel(
      title: 'Configuration Differences',
      child: Column(
        children: [
          for (final row in rows)
            _ConfigurationRow(
              row: row,
              runs: runs,
            ),
        ],
      ),
    );
  }
}

class _ConfigurationRow extends StatelessWidget {
  const _ConfigurationRow({
    required this.row,
    required this.runs,
  });

  final _ConfigRow row;
  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final values = runs.map(row.valueOf).toList(growable: false);
    final differs = values.toSet().length > 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(row.label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final value in values)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: differs
                          ? const Color(0xfff5a742).withValues(alpha: 0.12)
                          : Colors.white.withValues(alpha: 0.035),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      value,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailedComparisonTable extends StatelessWidget {
  const _DetailedComparisonTable({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Detailed Comparison',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TableHeader(runs: runs),
            const SizedBox(height: 8),
            for (final metric in _comparisonMetrics)
              _MetricTableRow(
                metric: metric,
                runs: runs,
              ),
          ],
        ),
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 190),
        for (final run in runs)
          SizedBox(
            width: 190,
            child: Text(
              cleanedRunName(run),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
      ],
    );
  }
}

class _MetricTableRow extends StatelessWidget {
  const _MetricTableRow({
    required this.metric,
    required this.runs,
  });

  final _ComparisonMetric metric;
  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final bestRun = _bestRunForMetric(runs, metric);
    final baseline = metric.valueOf(runs.first);
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          SizedBox(
            width: 190,
            child: Text(
              metric.label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          for (final run in runs)
            _MetricCell(
              run: run,
              metric: metric,
              baseline: baseline,
              isBest: bestRun?.id == run.id,
            ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.run,
    required this.metric,
    required this.baseline,
    required this.isBest,
  });

  final SavedRun run;
  final _ComparisonMetric metric;
  final double? baseline;
  final bool isBest;

  @override
  Widget build(BuildContext context) {
    final value = metric.valueOf(run);
    final diff = _difference(value, baseline);
    final improved = diff == null
        ? null
        : metric.lowerIsBetter
            ? diff < 0
            : diff > 0;
    final diffColor = improved == null
        ? const Color(0xff93a5af)
        : improved
            ? const Color(0xff21c89a)
            : const Color(0xffe45d4f);

    return Container(
      width: 190,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: isBest
            ? const Color(0xff21c89a).withValues(alpha: 0.11)
            : Colors.white.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isBest
              ? const Color(0xff21c89a).withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              metric.formatValue(run),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
          if (diff != null && diff.abs() > 0.001)
            Text(
              '${diff > 0 ? '+' : ''}${diff.toStringAsFixed(1)}%',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: diffColor,
                    fontWeight: FontWeight.w900,
                  ),
            ),
        ],
      ),
    );
  }

  double? _difference(double? value, double? base) {
    if (value == null || base == null || base == 0 || value == base) {
      return null;
    }
    return ((value - base) / base.abs()) * 100;
  }
}

SavedRun? _bestRunForSpec(List<SavedRun> runs, _WinnerSpec spec) {
  final validRuns = runs
      .where((run) => spec.valueOf(run) != null)
      .toList(growable: false);
  if (validRuns.isEmpty) {
    return null;
  }
  validRuns.sort((a, b) {
    final aValue = spec.valueOf(a)!;
    final bValue = spec.valueOf(b)!;
    return spec.lowerIsBetter
        ? aValue.compareTo(bValue)
        : bValue.compareTo(aValue);
  });
  return validRuns.first;
}

SavedRun? _bestRunForMetric(List<SavedRun> runs, _ComparisonMetric metric) {
  final spec = _WinnerSpec(
    label: metric.label,
    icon: Icons.analytics_rounded,
    color: const Color(0xff21c89a),
    lowerIsBetter: metric.lowerIsBetter,
    valueOf: metric.valueOf,
    formatValue: metric.formatValue,
  );
  return _bestRunForSpec(runs, spec);
}

final List<_WinnerSpec> _winnerSpecs = [
  _WinnerSpec(
    label: 'Best Throughput',
    icon: Icons.local_shipping_rounded,
    color: const Color(0xff21c89a),
    lowerIsBetter: false,
    valueOf: (run) => run.metrics.completedTransportTasks.toDouble(),
    formatValue: (run) => '${run.metrics.completedTransportTasks} tasks',
  ),
  _WinnerSpec(
    label: 'Best Delivery Time',
    icon: Icons.timer_rounded,
    color: const Color(0xff4aa3ff),
    lowerIsBetter: true,
    valueOf: averageDeliveryMetric,
    formatValue: (run) => formatOptionalMetric(
      averageDeliveryMetric(run),
      suffix: 't',
    ),
  ),
  _WinnerSpec(
    label: 'Lowest Energy',
    icon: Icons.bolt_rounded,
    color: const Color(0xffffa332),
    lowerIsBetter: true,
    valueOf: energyPerDeliveryMetric,
    formatValue: (run) => formatOptionalMetric(energyPerDeliveryMetric(run)),
  ),
  _WinnerSpec(
    label: 'Best Utilisation',
    icon: Icons.precision_manufacturing_rounded,
    color: const Color(0xff9b6df0),
    lowerIsBetter: false,
    valueOf: runUtilisation,
    formatValue: (run) => formatPercent(runUtilisation(run)),
  ),
  _WinnerSpec(
    label: 'Fewest Conflicts',
    icon: Icons.traffic_rounded,
    color: const Color(0xffe45d4f),
    lowerIsBetter: true,
    valueOf: (run) => run.metrics.routeConflictCount.toDouble(),
    formatValue: (run) => '${run.metrics.routeConflictCount} conflicts',
  ),
];

final List<_ComparisonMetric> _comparisonMetrics = [
  _ComparisonMetric(
    label: 'Transport tasks',
    lowerIsBetter: false,
    valueOf: (run) => run.metrics.completedTransportTasks.toDouble(),
    formatValue: (run) => '${run.metrics.completedTransportTasks}',
  ),
  _ComparisonMetric(
    label: 'Completed cargo',
    lowerIsBetter: false,
    valueOf: (run) => run.metrics.completedCargoItems.toDouble(),
    formatValue: (run) => '${run.metrics.completedCargoItems}',
  ),
  _ComparisonMetric(
    label: 'Avg delivery',
    lowerIsBetter: true,
    valueOf: averageDeliveryMetric,
    formatValue: (run) => formatOptionalMetric(
      averageDeliveryMetric(run),
      suffix: 't',
    ),
  ),
  _ComparisonMetric(
    label: 'Energy / delivery',
    lowerIsBetter: true,
    valueOf: energyPerDeliveryMetric,
    formatValue: (run) => formatOptionalMetric(energyPerDeliveryMetric(run)),
  ),
  _ComparisonMetric(
    label: 'Utilisation',
    lowerIsBetter: false,
    valueOf: runUtilisation,
    formatValue: (run) => formatPercent(runUtilisation(run)),
  ),
  _ComparisonMetric(
    label: 'Conflicts',
    lowerIsBetter: true,
    valueOf: (run) => run.metrics.routeConflictCount.toDouble(),
    formatValue: (run) => '${run.metrics.routeConflictCount}',
  ),
  _ComparisonMetric(
    label: 'Replans',
    lowerIsBetter: true,
    valueOf: (run) => run.metrics.routeReplanningCount.toDouble(),
    formatValue: (run) => '${run.metrics.routeReplanningCount}',
  ),
  _ComparisonMetric(
    label: 'Charger queue ticks',
    lowerIsBetter: true,
    valueOf: (run) => run.metrics.chargerQueueTicks.toDouble(),
    formatValue: (run) => '${run.metrics.chargerQueueTicks}',
  ),
  _ComparisonMetric(
    label: 'Battery failures',
    lowerIsBetter: true,
    valueOf: (run) => run.metrics.emergencyBatteryFailures.toDouble(),
    formatValue: (run) => '${run.metrics.emergencyBatteryFailures}',
  ),
];

class _WinnerSpec {
  const _WinnerSpec({
    required this.label,
    required this.icon,
    required this.color,
    required this.lowerIsBetter,
    required this.valueOf,
    required this.formatValue,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool lowerIsBetter;
  final double? Function(SavedRun run) valueOf;
  final String Function(SavedRun run) formatValue;
}

class _ComparisonMetric {
  const _ComparisonMetric({
    required this.label,
    required this.lowerIsBetter,
    required this.valueOf,
    required this.formatValue,
  });

  final String label;
  final bool lowerIsBetter;
  final double? Function(SavedRun run) valueOf;
  final String Function(SavedRun run) formatValue;
}

class _ConfigRow {
  const _ConfigRow(this.label, this.valueOf);

  final String label;
  final String Function(SavedRun run) valueOf;
}
