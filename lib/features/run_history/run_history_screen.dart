import 'package:flutter/material.dart';

import '../../app/robo_route_controller.dart';
import '../../shared/widgets/app_panel.dart';
import '../scenarios/scenario_models.dart';
import 'run_display_helpers.dart';

enum _RunStatusFilter {
  all,
  completed,
  empty,
}

enum _RunSortMode {
  newest,
  throughput,
  delivery,
  energy,
  conflicts,
}

class RunHistoryScreen extends StatefulWidget {
  const RunHistoryScreen({
    required this.controller,
    super.key,
  });

  final RoboRouteController controller;

  @override
  State<RunHistoryScreen> createState() => _RunHistoryScreenState();
}

class _RunHistoryScreenState extends State<RunHistoryScreen> {
  final Set<String> _selectedRunIds = {};
  late final TextEditingController _searchController;

  _RunStatusFilter _statusFilter = _RunStatusFilter.all;
  _RunSortMode _sortMode = _RunSortMode.newest;
  String _query = '';
  String? _focusedRunId;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final runs = widget.controller.savedRuns;
    final visibleRuns = _visibleRuns(runs);
    final focusedRun = _focusedRun(visibleRuns, runs);
    final selectedRuns = runs
        .where((run) => _selectedRunIds.contains(run.id))
        .toList(growable: false);
    final comparableSelectedRuns = selectedRuns
        .where(isComparableRun)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(
            onSaveCurrentRun: () {
              widget.controller.saveCurrentRun();
            },
            onExportCsv: () {
              widget.controller.exportComparisonCsv();
            },
          ),
          const SizedBox(height: 12),
          _HistoryToolbar(
            queryController: _searchController,
            selectedCount: _selectedRunIds.length,
            comparableSelectedCount: comparableSelectedRuns.length,
            statusFilter: _statusFilter,
            sortMode: _sortMode,
            onQueryChanged: (value) {
              setState(() {
                _query = value;
              });
            },
            onStatusFilterChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                _statusFilter = value;
              });
            },
            onSortModeChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                _sortMode = value;
              });
            },
            onCompareSelected: _compareSelectedRuns,
            onDeleteSelected: _selectedRunIds.isEmpty ? null : _deleteSelectedRuns,
          ),
          const SizedBox(height: 12),
          _HistorySummaryStrip(runs: runs),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final detailPanel = _RunDetailPanel(
                  run: focusedRun,
                  isSelected: focusedRun != null &&
                      _selectedRunIds.contains(focusedRun.id),
                  selectedComparableCount: comparableSelectedRuns.length,
                  onSelectedChanged: focusedRun == null
                      ? null
                      : (value) => _setRunSelected(focusedRun, value ?? false),
                  onCompareNow: _canCompare(comparableSelectedRuns)
                      ? _compareSelectedRuns
                      : null,
                );
                if (constraints.maxWidth < 1080) {
                  return Column(
                    children: [
                      Expanded(
                        child: _RunList(
                          runs: visibleRuns,
                          selectedRunIds: _selectedRunIds,
                          focusedRunId: focusedRun?.id,
                          onFocused: _focusRun,
                          onSelectedChanged: _setRunSelected,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(height: 300, child: detailPanel),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      child: _RunList(
                        runs: visibleRuns,
                        selectedRunIds: _selectedRunIds,
                        focusedRunId: focusedRun?.id,
                        onFocused: _focusRun,
                        onSelectedChanged: _setRunSelected,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(width: 410, child: detailPanel),
                  ],
                );
              },
            ),
          ),
          if (widget.controller.lastExportPath != null) ...[
            const SizedBox(height: 8),
            Text(
              widget.controller.lastExportPath!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  List<SavedRun> _visibleRuns(List<SavedRun> runs) {
    final query = _query.trim().toLowerCase();
    final visible = runs.where((run) {
      final status = savedRunStatus(run);
      final matchesStatus = switch (_statusFilter) {
        _RunStatusFilter.all => true,
        _RunStatusFilter.completed => status == SavedRunStatus.completed,
        _RunStatusFilter.empty => status == SavedRunStatus.empty,
      };
      if (!matchesStatus) {
        return false;
      }
      if (query.isEmpty) {
        return true;
      }
      final searchable = [
        cleanedRunName(run),
        savedRunStatusLabel(run),
        formatRunDate(run.finishedAt),
        '${run.robotCount} robots',
        '${run.chargerCount} chargers',
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList(growable: false);

    return [...visible]..sort(_compareRunsForSort);
  }

  int _compareRunsForSort(SavedRun a, SavedRun b) {
    switch (_sortMode) {
      case _RunSortMode.newest:
        return b.finishedAt.compareTo(a.finishedAt);
      case _RunSortMode.throughput:
        return b.metrics.completedTransportTasks
            .compareTo(a.metrics.completedTransportTasks);
      case _RunSortMode.delivery:
        return _compareNullableMetric(
          averageDeliveryMetric(a),
          averageDeliveryMetric(b),
          lowerIsBetter: true,
        );
      case _RunSortMode.energy:
        return _compareNullableMetric(
          energyPerDeliveryMetric(a),
          energyPerDeliveryMetric(b),
          lowerIsBetter: true,
        );
      case _RunSortMode.conflicts:
        return a.metrics.routeConflictCount
            .compareTo(b.metrics.routeConflictCount);
    }
  }

  int _compareNullableMetric(
    double? a,
    double? b, {
    required bool lowerIsBetter,
  }) {
    if (a == null && b == null) {
      return 0;
    }
    if (a == null) {
      return 1;
    }
    if (b == null) {
      return -1;
    }
    return lowerIsBetter ? a.compareTo(b) : b.compareTo(a);
  }

  SavedRun? _focusedRun(List<SavedRun> visibleRuns, List<SavedRun> allRuns) {
    if (_focusedRunId != null) {
      for (final run in allRuns) {
        if (run.id == _focusedRunId) {
          return run;
        }
      }
    }
    if (visibleRuns.isEmpty) {
      return null;
    }
    return visibleRuns.first;
  }

  void _focusRun(SavedRun run) {
    setState(() {
      _focusedRunId = run.id;
    });
  }

  void _setRunSelected(SavedRun run, bool selected) {
    setState(() {
      _focusedRunId = run.id;
      if (selected) {
        _selectedRunIds.add(run.id);
      } else {
        _selectedRunIds.remove(run.id);
      }
    });
  }

  bool _canCompare(List<SavedRun> selectedRuns) {
    return selectedRuns.length >= 2 && selectedRuns.length <= 4;
  }

  void _compareSelectedRuns() {
    final runs = widget.controller.savedRuns
        .where((run) => _selectedRunIds.contains(run.id) && isComparableRun(run))
        .toList(growable: false);
    if (runs.length < 2 || runs.length > 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select 2 to 4 completed runs to compare.'),
        ),
      );
      return;
    }
    widget.controller.compareRuns(runs.map((run) => run.id));
  }

  Future<void> _deleteSelectedRuns() async {
    final ids = Set<String>.from(_selectedRunIds);
    setState(() {
      _selectedRunIds.clear();
      if (ids.contains(_focusedRunId)) {
        _focusedRunId = null;
      }
    });
    await widget.controller.deleteSavedRuns(ids);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.onSaveCurrentRun,
    required this.onExportCsv,
  });

  final VoidCallback onSaveCurrentRun;
  final VoidCallback onExportCsv;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Run History',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                'Select completed runs, review details, then compare results.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: onSaveCurrentRun,
          icon: const Icon(Icons.save_alt_rounded),
          label: const Text('Save Current Run'),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: onExportCsv,
          icon: const Icon(Icons.table_view_rounded),
          label: const Text('Export CSV'),
        ),
      ],
    );
  }
}

class _HistoryToolbar extends StatelessWidget {
  const _HistoryToolbar({
    required this.queryController,
    required this.selectedCount,
    required this.comparableSelectedCount,
    required this.statusFilter,
    required this.sortMode,
    required this.onQueryChanged,
    required this.onStatusFilterChanged,
    required this.onSortModeChanged,
    required this.onCompareSelected,
    required this.onDeleteSelected,
  });

  final TextEditingController queryController;
  final int selectedCount;
  final int comparableSelectedCount;
  final _RunStatusFilter statusFilter;
  final _RunSortMode sortMode;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<_RunStatusFilter?> onStatusFilterChanged;
  final ValueChanged<_RunSortMode?> onSortModeChanged;
  final VoidCallback onCompareSelected;
  final VoidCallback? onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 270,
            height: 38,
            child: TextField(
              controller: queryController,
              onChanged: onQueryChanged,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                hintText: 'Search runs',
                isDense: true,
              ),
            ),
          ),
          _DropdownBox<_RunStatusFilter>(
            value: statusFilter,
            items: const {
              _RunStatusFilter.all: 'All statuses',
              _RunStatusFilter.completed: 'Completed',
              _RunStatusFilter.empty: 'Empty',
            },
            onChanged: onStatusFilterChanged,
          ),
          _DropdownBox<_RunSortMode>(
            value: sortMode,
            items: const {
              _RunSortMode.newest: 'Newest',
              _RunSortMode.throughput: 'Best throughput',
              _RunSortMode.delivery: 'Lowest delivery',
              _RunSortMode.energy: 'Lowest energy',
              _RunSortMode.conflicts: 'Fewest conflicts',
            },
            onChanged: onSortModeChanged,
          ),
          _ToolbarCount(
            value: '$selectedCount selected',
            icon: Icons.check_box_rounded,
          ),
          FilledButton.icon(
            onPressed: comparableSelectedCount >= 2 &&
                    comparableSelectedCount <= 4
                ? onCompareSelected
                : null,
            icon: const Icon(Icons.compare_arrows_rounded),
            label: Text('Compare $comparableSelectedCount'),
          ),
          OutlinedButton.icon(
            onPressed: onDeleteSelected,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _DropdownBox<T> extends StatelessWidget {
  const _DropdownBox({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        color: colors.surfaceContainerHighest.withValues(alpha: 0.18),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          dropdownColor: colors.surface,
          onChanged: onChanged,
          items: [
            for (final entry in items.entries)
              DropdownMenuItem<T>(
                value: entry.key,
                child: Text(entry.value),
              ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarCount extends StatelessWidget {
  const _ToolbarCount({
    required this.value,
    required this.icon,
  });

  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xffa9b8c2)),
          const SizedBox(width: 7),
          Text(
            value,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _HistorySummaryStrip extends StatelessWidget {
  const _HistorySummaryStrip({
    required this.runs,
  });

  final List<SavedRun> runs;

  @override
  Widget build(BuildContext context) {
    final completedRuns = runs.where(isComparableRun).toList(growable: false);
    final bestThroughput = completedRuns.isEmpty
        ? null
        : completedRuns
            .map((run) => run.metrics.completedTransportTasks)
            .reduce((a, b) => a > b ? a : b);
    final bestUtilisation = completedRuns.isEmpty
        ? null
        : completedRuns
            .map(runUtilisation)
            .reduce((a, b) => a > b ? a : b);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _SummaryPill(
            label: 'Runs',
            value: '${runs.length}',
            icon: Icons.history_rounded,
          ),
          _SummaryPill(
            label: 'Completed',
            value: '${completedRuns.length}',
            icon: Icons.check_circle_rounded,
          ),
          _SummaryPill(
            label: 'Best Throughput',
            value: bestThroughput == null ? '-' : '$bestThroughput',
            icon: Icons.local_shipping_rounded,
          ),
          _SummaryPill(
            label: 'Best Utilisation',
            value: bestUtilisation == null ? '-' : formatPercent(bestUtilisation),
            icon: Icons.precision_manufacturing_rounded,
          ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: const Color(0xff9db0bb)),
          const SizedBox(width: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _RunList extends StatelessWidget {
  const _RunList({
    required this.runs,
    required this.selectedRunIds,
    required this.focusedRunId,
    required this.onFocused,
    required this.onSelectedChanged,
  });

  final List<SavedRun> runs;
  final Set<String> selectedRunIds;
  final String? focusedRunId;
  final ValueChanged<SavedRun> onFocused;
  final void Function(SavedRun run, bool selected) onSelectedChanged;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Runs',
      trailing: Text(
        '${runs.length} shown',
        style: Theme.of(context).textTheme.labelSmall,
      ),
      expandChild: true,
      child: runs.isEmpty
          ? const Center(child: Text('No runs match the current filters.'))
          : ListView.builder(
              itemCount: runs.length,
              itemBuilder: (context, index) {
                final run = runs[index];
                return _RunCard(
                  run: run,
                  isSelected: selectedRunIds.contains(run.id),
                  isFocused: focusedRunId == run.id,
                  onTap: () => onFocused(run),
                  onSelectedChanged: (value) {
                    onSelectedChanged(run, value ?? false);
                  },
                );
              },
            ),
    );
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard({
    required this.run,
    required this.isSelected,
    required this.isFocused,
    required this.onTap,
    required this.onSelectedChanged,
  });

  final SavedRun run;
  final bool isSelected;
  final bool isFocused;
  final VoidCallback onTap;
  final ValueChanged<bool?> onSelectedChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = savedRunStatusColor(run);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isFocused
                  ? colors.primary.withValues(alpha: 0.09)
                  : Colors.white.withValues(alpha: 0.025),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isFocused
                    ? colors.primary.withValues(alpha: 0.35)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(value: isSelected, onChanged: onSelectedChanged),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              cleanedRunName(run),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusChip(run: run),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          _MetaText(
                            icon: Icons.schedule_rounded,
                            text: formatRunDate(run.finishedAt),
                          ),
                          _MetaText(
                            icon: Icons.timer_rounded,
                            text: formatRunDuration(run.durationTicks),
                          ),
                          _MetaText(
                            icon: Icons.precision_manufacturing_rounded,
                            text: '${run.robotCount} robots',
                          ),
                          _MetaText(
                            icon: Icons.ev_station_rounded,
                            text: '${run.chargerCount} chargers',
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _MiniMetric(
                            label: 'Tasks',
                            value: '${run.metrics.completedTransportTasks}',
                          ),
                          _MiniMetric(
                            label: 'Cargo',
                            value: '${run.metrics.completedCargoItems}',
                          ),
                          _MiniMetric(
                            label: 'Avg',
                            value: formatOptionalMetric(
                              averageDeliveryMetric(run),
                              suffix: 't',
                            ),
                          ),
                          _MiniMetric(
                            label: 'Energy',
                            value: formatOptionalMetric(
                              energyPerDeliveryMetric(run),
                            ),
                          ),
                          _MiniMetric(
                            label: 'Use',
                            value: formatPercent(runUtilisation(run)),
                          ),
                          _MiniMetric(
                            label: 'Conflicts',
                            value: '${run.metrics.routeConflictCount}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  savedRunStatus(run) == SavedRunStatus.completed
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  color: statusColor,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RunDetailPanel extends StatelessWidget {
  const _RunDetailPanel({
    required this.run,
    required this.isSelected,
    required this.selectedComparableCount,
    required this.onSelectedChanged,
    required this.onCompareNow,
  });

  final SavedRun? run;
  final bool isSelected;
  final int selectedComparableCount;
  final ValueChanged<bool?>? onSelectedChanged;
  final VoidCallback? onCompareNow;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Selected Run',
      trailing: run == null ? null : _StatusChip(run: run!),
      expandChild: true,
      child: run == null
          ? const Center(child: Text('Select a run to inspect details.'))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cleanedRunName(run!),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatRunDate(run!.finishedAt)}  |  ${formatRunDuration(run!.durationTicks)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  _DetailSection(
                    title: 'Performance',
                    rows: [
                      _DetailRowData(
                        'Transport tasks',
                        '${run!.metrics.completedTransportTasks}',
                      ),
                      _DetailRowData(
                        'Completed cargo',
                        '${run!.metrics.completedCargoItems}',
                      ),
                      _DetailRowData(
                        'Average delivery',
                        formatOptionalMetric(
                          averageDeliveryMetric(run!),
                          suffix: 't',
                        ),
                      ),
                      _DetailRowData(
                        'Energy / delivery',
                        formatOptionalMetric(energyPerDeliveryMetric(run!)),
                      ),
                      _DetailRowData(
                        'Utilisation',
                        formatPercent(runUtilisation(run!)),
                      ),
                      _DetailRowData(
                        'Conflicts',
                        '${run!.metrics.routeConflictCount}',
                      ),
                      _DetailRowData(
                        'Replans',
                        '${run!.metrics.routeReplanningCount}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _DetailSection(
                    title: 'Scenario',
                    rows: [
                      _DetailRowData('Status', savedRunStatusLabel(run!)),
                      _DetailRowData('Robots', '${run!.robotCount}'),
                      _DetailRowData('Chargers', '${run!.chargerCount}'),
                      _DetailRowData('Seed', '${run!.seed}'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onSelectedChanged == null
                            ? null
                            : () => onSelectedChanged!(!isSelected),
                        icon: Icon(
                          isSelected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                        ),
                        label: Text(isSelected ? 'Selected' : 'Select'),
                      ),
                      FilledButton.icon(
                        onPressed: onCompareNow,
                        icon: const Icon(Icons.compare_arrows_rounded),
                        label: Text('Compare $selectedComparableCount'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.title,
    required this.rows,
  });

  final String title;
  final List<_DetailRowData> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
        ),
        const SizedBox(height: 8),
        for (final row in rows) _DetailRow(row: row),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.row,
  });

  final _DetailRowData row;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(row.label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Text(
            row.value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _DetailRowData {
  const _DetailRowData(this.label, this.value);

  final String label;
  final String value;
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.run,
  });

  final SavedRun run;

  @override
  Widget build(BuildContext context) {
    final color = savedRunStatusColor(run);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Text(
        savedRunStatusLabel(run),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
            ),
      ),
    );
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xff94a5af)),
        const SizedBox(width: 5),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}
