import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/robo_route_controller.dart';
import '../../shared/widgets/app_panel.dart';
import '../renderer/warehouse_map.dart';
import '../scenarios/scenario_models.dart';

const _unavailable = '\u2014';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.controller,
    super.key,
  });

  final RoboRouteController controller;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _inspectorOpen = false;
  bool _inspectorPinned = false;
  bool _inspectorOpenBeforeFocus = false;
  bool _inspectorPinnedBeforeFocus = false;
  bool _mapFocusMode = false;
  bool _eventLogCollapsed = false;
  bool _runSummaryCollapsed = false;
  bool _mapViewportTouched = false;
  int _zoomPercent = 100;
  String? _lastAutoFitScenarioKey;
  Size? _lastAutoFitViewportSize;
  double _inspectorWidth = 332;
  late final TransformationController _mapController;

  @override
  void initState() {
    super.initState();
    _mapController = TransformationController();
    _mapController.addListener(_syncZoomPercent);
  }

  @override
  void dispose() {
    _mapController.removeListener(_syncZoomPercent);
    _mapController.dispose();
    super.dispose();
  }

  void _handleRobotSelected(String? robotId) {
    widget.controller.selectRobot(robotId);
    if (robotId != null && !_mapFocusMode) {
      setState(() => _inspectorOpen = true);
    } else if (robotId == null && !_inspectorPinned) {
      setState(() => _inspectorOpen = false);
    }
  }

  void _toggleMapFocusMode() {
    setState(() {
      if (!_mapFocusMode) {
        _inspectorOpenBeforeFocus = _inspectorOpen;
        _inspectorPinnedBeforeFocus = _inspectorPinned;
        _mapFocusMode = true;
        _inspectorOpen = false;
        return;
      }
      _mapFocusMode = false;
      _inspectorOpen = _inspectorOpenBeforeFocus;
      _inspectorPinned = _inspectorPinnedBeforeFocus;
    });
  }

  void _zoomMap(double factor) {
    _mapViewportTouched = true;
    _mapController.value = Matrix4.copy(_mapController.value)..scale(factor);
  }

  void _fitMap(BoxConstraints constraints, SimulationState state) {
    const cellSize = 40.0;
    final mapWidth = state.scenario.layout.width * cellSize;
    final mapHeight = state.scenario.layout.height * cellSize;
    final viewportWidth = math.max(1.0, constraints.maxWidth);
    final viewportHeight = math.max(1.0, constraints.maxHeight);
    final scale = math.min(viewportWidth / mapWidth, viewportHeight / mapHeight)
        .clamp(0.4, 3.2)
        .toDouble();
    final dx = (viewportWidth - mapWidth * scale) / 2;
    final dy = (viewportHeight - mapHeight * scale) / 2;
    _mapController.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(scale);
  }

  void _fitMapFromControl(BoxConstraints constraints, SimulationState state) {
    _fitMap(constraints, state);
    _mapViewportTouched = false;
    _lastAutoFitScenarioKey = _scenarioViewportKey(state);
    _lastAutoFitViewportSize = Size(constraints.maxWidth, constraints.maxHeight);
  }

  void _centerSelectedRobot(BoxConstraints constraints, SimulationState state) {
    final robot = state.selectedRobot;
    if (robot == null) {
      return;
    }
    const cellSize = 40.0;
    final scale =
        _mapController.value.getMaxScaleOnAxis().clamp(0.4, 3.2).toDouble();
    final dx =
        constraints.maxWidth / 2 - (robot.position.x + 0.5) * cellSize * scale;
    final dy =
        constraints.maxHeight / 2 - (robot.position.y + 0.5) * cellSize * scale;
    _mapController.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(scale);
  }

  void _syncZoomPercent() {
    final next = (_mapController.value.getMaxScaleOnAxis() * 100)
        .round()
        .clamp(40, 320)
        .toInt();
    if (next == _zoomPercent || !mounted) {
      return;
    }
    setState(() => _zoomPercent = next);
  }

  void _markMapViewportTouched() {
    _mapViewportTouched = true;
  }

  void _maybeAutoFitMap(BoxConstraints constraints, SimulationState state) {
    final key = _scenarioViewportKey(state);
    final size = Size(constraints.maxWidth, constraints.maxHeight);
    final previousSize = _lastAutoFitViewportSize;
    final drasticResize = previousSize != null &&
        !_mapViewportTouched &&
        ((previousSize.width - size.width).abs() > 220 ||
            (previousSize.height - size.height).abs() > 180);
    if (_lastAutoFitScenarioKey == key && !drasticResize) {
      return;
    }
    _lastAutoFitScenarioKey = key;
    _lastAutoFitViewportSize = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || constraints.maxWidth <= 0 || constraints.maxHeight <= 0) {
        return;
      }
      _fitMap(constraints, state);
    });
  }

  String _scenarioViewportKey(SimulationState state) {
    final layout = state.scenario.layout;
    return '${state.scenario.config.name}-${layout.width}x${layout.height}-${state.robots.length}-${layout.shelves.length}';
  }

  void _toggleInspectorManually() {
    setState(() {
      final opening = !_inspectorOpen;
      _inspectorOpen = opening;
      _inspectorPinned = opening;
    });
  }

  void _closeInspector() {
    setState(() {
      _inspectorOpen = false;
      _inspectorPinned = false;
    });
  }

  void _runAgain() {
    widget.controller.reset();
    widget.controller.start();
  }

  void _handleEscape() {
    if (_mapFocusMode) {
      _toggleMapFocusMode();
      return;
    }
    if (_inspectorOpen) {
      _closeInspector();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final state = controller.simulation;
    final inspectorVisible =
        _inspectorOpen && (_inspectorPinned || state.selectedRobot != null);
    return Focus(
      autofocus: true,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF): _toggleMapFocusMode,
          const SingleActivator(
            LogicalKeyboardKey.keyF,
            control: true,
            shift: true,
          ): _toggleMapFocusMode,
          const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 1150;
            final horizontalPadding = compact ? 14.0 : 22.0;
            final availableInspectorWidth =
                math.max(290.0, constraints.maxWidth - 96);
            final inspectorWidth = _inspectorWidth
                .clamp(290.0, math.min(440.0, availableInspectorWidth))
                .toDouble();
            final layoutDuration = MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 190);
            final inspectorReserveWidth =
                inspectorVisible ? inspectorWidth + 10 : 0.0;
            final content = Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                18,
                horizontalPadding,
                16,
              ),
              child: Column(
                children: [
                  _DashboardHeader(
                    controller: controller,
                    inspectorOpen: inspectorVisible,
                    onToggleInspector: _toggleInspectorManually,
                    onRunAgain: _runAgain,
                  ),
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    child: _mapFocusMode
                        ? Padding(
                            key: const ValueKey('focus-summary-strip'),
                            padding: const EdgeInsets.only(top: 8, bottom: 8),
                            child: _CompactScenarioStrip(state: state),
                          )
                        : Padding(
                            key: const ValueKey('standard-summary-cards'),
                            padding: const EdgeInsets.only(top: 10, bottom: 12),
                            child: _SummaryCards(state: state),
                          ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        AnimatedPadding(
                          duration: layoutDuration,
                          curve: Curves.easeOutCubic,
                          padding: EdgeInsets.only(
                            right: inspectorReserveWidth,
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: _WarehouseFloorPanel(
                                  controller: controller,
                                  mapFocusMode: _mapFocusMode,
                                  zoomPercent: _zoomPercent,
                                  mapController: _mapController,
                                  onToggleMapFocus: _toggleMapFocusMode,
                                  onRobotSelected: _handleRobotSelected,
                                  onViewportInteraction:
                                      _markMapViewportTouched,
                                  onViewportReady: (mapConstraints) {
                                    _maybeAutoFitMap(mapConstraints, state);
                                  },
                                  onZoomIn: () => _zoomMap(1.16),
                                  onZoomOut: () => _zoomMap(0.86),
                                  onFit: (mapConstraints) {
                                    _fitMapFromControl(mapConstraints, state);
                                  },
                                  onCenterSelected: (mapConstraints) {
                                    _centerSelectedRobot(mapConstraints, state);
                                  },
                                ),
                              ),
                              if (_mapFocusMode) ...[
                                const SizedBox(height: 8),
                                _FocusMapStatusStrip(
                                  state: state,
                                  zoomPercent: _zoomPercent,
                                ),
                              ] else ...[
                                const SizedBox(height: 10),
                                _BottomDashboardPanels(
                                  state: state,
                                  eventLogCollapsed: _eventLogCollapsed,
                                  runSummaryCollapsed: _runSummaryCollapsed,
                                  onToggleEventLog: () {
                                    setState(() {
                                      _eventLogCollapsed = !_eventLogCollapsed;
                                    });
                                  },
                                  onToggleRunSummary: () {
                                    setState(() {
                                      _runSummaryCollapsed =
                                          !_runSummaryCollapsed;
                                    });
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          bottom: 0,
                          width: inspectorWidth + 10,
                          child: IgnorePointer(
                            ignoring: !inspectorVisible,
                            child: _AnimatedInspectorSlot(
                              width: inspectorWidth + 10,
                              visible: inspectorVisible,
                              child: _ResizableInspectorShell(
                                onDrag: (delta) {
                                  setState(() {
                                    _inspectorWidth =
                                        (_inspectorWidth - delta)
                                            .clamp(290.0, 440.0)
                                            .toDouble();
                                  });
                                },
                                child: _RobotInspectorDrawer(
                                  controller: controller,
                                  onClose: _closeInspector,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
            return content;
          },
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.controller,
    required this.inspectorOpen,
    required this.onToggleInspector,
    required this.onRunAgain,
  });

  final RoboRouteController controller;
  final bool inspectorOpen;
  final VoidCallback onToggleInspector;
  final VoidCallback onRunAgain;

  @override
  Widget build(BuildContext context) {
    final state = controller.simulation;
    final status = _dashboardStatus(state);
    final completed = state.tick >= state.scenario.config.simulationDuration;
    final canSave = state.metrics.completedCargoItems > 0 ||
        state.metrics.completedTransportTasks > 0;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'RoboRoute Operations Dashboard',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xfff7fbfd),
                    ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      completed
                          ? 'Run completed \u2022 ${state.tick} ticks'
                          : 'Tick ${state.tick}',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xffb6c3ca),
                          ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _StatusDot(
                    label: status.label,
                    color: status.color,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: SingleChildScrollView(
            reverse: true,
            scrollDirection: Axis.horizontal,
            child: completed
                ? _CompletedToolbar(
                    controller: controller,
                    canSave: canSave,
                    inspectorOpen: inspectorOpen,
                    onRunAgain: onRunAgain,
                    onToggleInspector: onToggleInspector,
                  )
                : _LiveToolbar(
                    controller: controller,
                    state: state,
                    inspectorOpen: inspectorOpen,
                    onToggleInspector: onToggleInspector,
                  ),
          ),
        ),
      ],
    );
  }
}

class _LiveToolbar extends StatelessWidget {
  const _LiveToolbar({
    required this.controller,
    required this.state,
    required this.inspectorOpen,
    required this.onToggleInspector,
  });

  final RoboRouteController controller;
  final SimulationState state;
  final bool inspectorOpen;
  final VoidCallback onToggleInspector;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Tooltip(
          message: state.isRunning ? 'Pause simulation' : 'Start simulation',
          child: SizedBox(
            width: 112,
            child: FilledButton.icon(
              onPressed: state.isRunning ? controller.pause : controller.start,
              icon: Icon(
                state.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(state.isRunning ? 'Pause' : 'Start'),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: state.isRunning
              ? 'Pause before stepping manually'
              : 'Advance one deterministic tick',
          child: OutlinedButton.icon(
            onPressed: state.isRunning ? null : controller.step,
            icon: const Icon(Icons.skip_next_rounded),
            label: const Text('Step'),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Reset the current simulation',
          child: OutlinedButton.icon(
            onPressed: controller.reset,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Reset'),
          ),
        ),
        const SizedBox(width: 8),
        _InspectorButton(
          inspectorOpen: inspectorOpen,
          onToggleInspector: onToggleInspector,
        ),
      ],
    );
  }
}

class _CompletedToolbar extends StatelessWidget {
  const _CompletedToolbar({
    required this.controller,
    required this.canSave,
    required this.inspectorOpen,
    required this.onRunAgain,
    required this.onToggleInspector,
  });

  final RoboRouteController controller;
  final bool canSave;
  final bool inspectorOpen;
  final VoidCallback onRunAgain;
  final VoidCallback onToggleInspector;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Tooltip(
          message: 'Reset and run this scenario again',
          child: FilledButton.icon(
            onPressed: onRunAgain,
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Run Again'),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Save current run summary',
          child: OutlinedButton.icon(
            onPressed: canSave
                ? () {
                    controller.saveCurrentRun();
                  }
                : null,
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Save Run'),
          ),
        ),
        const SizedBox(width: 8),
        _InspectorButton(
          inspectorOpen: inspectorOpen,
          onToggleInspector: onToggleInspector,
        ),
        const SizedBox(width: 4),
        PopupMenuButton<_CompletedAction>(
          tooltip: 'More run actions',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (value) {
            switch (value) {
              case _CompletedAction.compare:
                controller.setSection(AppSection.comparison);
                break;
              case _CompletedAction.reset:
                controller.reset();
                break;
              case _CompletedAction.scenarioBuilder:
                controller.setSection(AppSection.scenarios);
                break;
            }
          },
          itemBuilder: (context) {
            return const [
              PopupMenuItem(
                value: _CompletedAction.compare,
                child: Text('Compare Runs'),
              ),
              PopupMenuItem(
                value: _CompletedAction.reset,
                child: Text('Reset'),
              ),
              PopupMenuItem(
                value: _CompletedAction.scenarioBuilder,
                child: Text('Return to Scenario Builder'),
              ),
            ];
          },
        ),
      ],
    );
  }
}

class _InspectorButton extends StatelessWidget {
  const _InspectorButton({
    required this.inspectorOpen,
    required this.onToggleInspector,
  });

  final bool inspectorOpen;
  final VoidCallback onToggleInspector;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: inspectorOpen ? 'Hide robot inspector' : 'Show robot inspector',
      child: OutlinedButton.icon(
        onPressed: onToggleInspector,
        icon: const Icon(Icons.info_outline_rounded),
        label: const Text('Inspector'),
        style: OutlinedButton.styleFrom(
          backgroundColor:
              inspectorOpen ? const Color(0xff24313a) : Colors.transparent,
        ),
      ),
    );
  }
}

enum _CompletedAction { compare, reset, scenarioBuilder }

class _StatusDot extends StatelessWidget {
  const _StatusDot({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }
}

_DashboardStatus _dashboardStatus(SimulationState state) {
  if (state.isRunning) {
    return const _DashboardStatus('Running', Color(0xff00bfa6));
  }
  if (state.tick >= state.scenario.config.simulationDuration) {
    return const _DashboardStatus('Completed', Color(0xff3b9dff));
  }
  if (state.tick > 0) {
    return const _DashboardStatus('Paused', Color(0xffe7af45));
  }
  return const _DashboardStatus('Ready', Color(0xff35c57a));
}

class _DashboardStatus {
  const _DashboardStatus(this.label, this.color);

  final String label;
  final Color color;
}

class _SummaryCards extends StatelessWidget {
  const _SummaryCards({required this.state});

  final SimulationState state;

  @override
  Widget build(BuildContext context) {
    return _CompactScenarioStrip(state: state);
  }
}

class _CompactScenarioStrip extends StatelessWidget {
  const _CompactScenarioStrip({required this.state});

  final SimulationState state;

  @override
  Widget build(BuildContext context) {
    final robots = state.robots;
    final activeRobots = robots.where((robot) {
      return robot.state != RobotState.idle &&
          robot.state != RobotState.returningToBase;
    }).length;
    final chargingStations = state.scenario.layout.stations
        .where((station) => station.type == StationType.charging)
        .length;
    final layout = state.scenario.layout;
    final blockedCells =
        layout.shelves.length + layout.temporaryObstacles.length;
    final obstaclePct =
        blockedCells / math.max(1, layout.width * layout.height) * 100;
    final complexity = obstaclePct < 8
        ? 'Low complexity'
        : obstaclePct < 16
            ? 'Medium complexity'
            : 'High complexity';
    final pendingTasks =
        state.tasks.where((task) => task.state == TaskState.waiting).length;
    final scenarioItems = [
      _ScenarioStripItem(
        icon: Icons.smart_toy_rounded,
        text: '$activeRobots / ${robots.length} robots active',
      ),
      _ScenarioStripItem(
        icon: Icons.assignment_turned_in_rounded,
        text: '${state.tasks.length} tasks, $pendingTasks waiting',
      ),
      _ScenarioStripItem(
        icon: Icons.ev_station_rounded,
        text: '$chargingStations chargers',
      ),
      _ScenarioStripItem(
        icon: Icons.grid_view_rounded,
        text: '$complexity',
      ),
      _ScenarioStripItem(
        icon: Icons.straighten_rounded,
        text: '${layout.width} x ${layout.height} grid',
      ),
    ];
    final metricItems = [
      for (final metric in _operationalSummaryCardData(state))
        _ScenarioStripItem(
          icon: metric.icon,
          text: '${metric.title} ${metric.value}',
          color: metric.color,
          hint: '${metric.hint} ${metric.supportingText}.',
        ),
    ];

    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xff10191e),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < scenarioItems.length; i++) ...[
              _ScenarioStripChip(item: scenarioItems[i]),
              if (i != scenarioItems.length - 1) const SizedBox(width: 12),
            ],
            const _StripDivider(),
            for (var i = 0; i < metricItems.length; i++) ...[
              _ScenarioStripChip(item: metricItems[i]),
              if (i != metricItems.length - 1) const SizedBox(width: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScenarioStripItem {
  const _ScenarioStripItem({
    required this.icon,
    required this.text,
    this.color,
    this.hint,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final String? hint;
}

class _ScenarioStripChip extends StatelessWidget {
  const _ScenarioStripChip({required this.item});

  final _ScenarioStripItem item;

  @override
  Widget build(BuildContext context) {
    final color = item.color ?? const Color(0xff8fa1ad);
    final chip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(item.icon, size: 15, color: color),
        const SizedBox(width: 6),
        Text(
          item.text,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: const Color(0xffb9c6cc),
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
    final hint = item.hint;
    if (hint == null) {
      return chip;
    }
    return Tooltip(
      message: hint,
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        child: chip,
      ),
    );
  }
}

class _StripDivider extends StatelessWidget {
  const _StripDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      color: Colors.white.withValues(alpha: 0.12),
    );
  }
}

class _SummaryCardData {
  const _SummaryCardData({
    required this.title,
    required this.value,
    required this.supportingText,
    required this.icon,
    required this.color,
    required this.hint,
  });

  final String title;
  final String value;
  final String supportingText;
  final IconData icon;
  final Color color;
  final String hint;
}

List<_SummaryCardData> _operationalSummaryCardData(SimulationState state) {
  final metrics = state.metrics;
  final utilisation = metrics.utilisationFor(
    state.scenario.config.robotCount,
    state.tick,
  );
  return [
    _SummaryCardData(
      title: 'Throughput',
      value: metrics.completedCargoItems.toString(),
      supportingText: '${metrics.completedTransportTasks} transport tasks',
      icon: Icons.inventory_2_rounded,
      color: const Color(0xff35c57a),
      hint:
          'Completed cargo items. Transport tasks are finished pickup/dropoff jobs in this run.',
    ),
    _SummaryCardData(
      title: 'Avg Delivery',
      value: '${metrics.averageCargoCompletionTime.toStringAsFixed(1)}t',
      supportingText: 'per completed cargo item',
      icon: Icons.timer_rounded,
      color: const Color(0xff3b9dff),
      hint:
          'Average cargo completion time in simulation ticks, measured from cargo creation to final workflow completion.',
    ),
    _SummaryCardData(
      title: 'Energy / Delivery',
      value: metrics.energyPerDelivery.toStringAsFixed(1),
      supportingText: 'energy per completed cargo',
      icon: Icons.bolt_rounded,
      color: const Color(0xfff59a32),
      hint:
          'Average energy consumed for each completed cargo item. Shows 0.0 until cargo has completed.',
    ),
    _SummaryCardData(
      title: 'Utilisation',
      value: '${(utilisation * 100).toStringAsFixed(0)}%',
      supportingText: 'moving time across fleet',
      icon: Icons.precision_manufacturing_rounded,
      color: const Color(0xff9867e8),
      hint:
          'Share of available robot time spent actively moving or working instead of sitting idle.',
    ),
    _SummaryCardData(
      title: 'Conflicts',
      value: metrics.routeConflictCount.toString(),
      supportingText: '${metrics.routeReplanningCount} replans',
      icon: Icons.traffic_rounded,
      color: const Color(0xffe26464),
      hint:
          'Traffic conflicts detected by the simulator. Replans show how often routes were recalculated around congestion.',
    ),
  ];
}

class _WarehouseFloorPanel extends StatelessWidget {
  const _WarehouseFloorPanel({
    required this.controller,
    required this.mapFocusMode,
    required this.zoomPercent,
    required this.mapController,
    required this.onToggleMapFocus,
    required this.onRobotSelected,
    required this.onViewportInteraction,
    required this.onViewportReady,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFit,
    required this.onCenterSelected,
  });

  final RoboRouteController controller;
  final bool mapFocusMode;
  final int zoomPercent;
  final TransformationController mapController;
  final VoidCallback onToggleMapFocus;
  final ValueChanged<String?> onRobotSelected;
  final VoidCallback onViewportInteraction;
  final ValueChanged<BoxConstraints> onViewportReady;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final ValueChanged<BoxConstraints> onFit;
  final ValueChanged<BoxConstraints> onCenterSelected;

  @override
  Widget build(BuildContext context) {
    final state = controller.simulation;
    final selectedRobot = state.selectedRobot;
    return AppPanel(
      title: 'Warehouse Floor',
      trailing: _WarehousePanelActions(
        controller: controller,
        mapFocusMode: mapFocusMode,
        onToggleMapFocus: onToggleMapFocus,
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      expandChild: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          onViewportReady(constraints);
          return Stack(
            children: [
              WarehouseMap(
                state: state,
                transformationController: mapController,
                onRobotSelected: onRobotSelected,
                onViewportInteraction: onViewportInteraction,
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: _WarehouseMapControls(
                  zoomPercent: zoomPercent,
                  onZoomIn: onZoomIn,
                  onZoomOut: onZoomOut,
                  onFit: () => onFit(constraints),
                  onCenterSelected: selectedRobot == null
                      ? null
                      : () => onCenterSelected(constraints),
                ),
              ),
              if (selectedRobot != null)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: _SelectedMapStatus(robot: selectedRobot),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _WarehousePanelActions extends StatelessWidget {
  const _WarehousePanelActions({
    required this.controller,
    required this.mapFocusMode,
    required this.onToggleMapFocus,
  });

  final RoboRouteController controller;
  final bool mapFocusMode;
  final VoidCallback onToggleMapFocus;

  @override
  Widget build(BuildContext context) {
    final state = controller.simulation;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.end,
      children: [
        _MapFocusToggle(
          value: mapFocusMode,
          onPressed: onToggleMapFocus,
        ),
        _LayerToggle(
          label: 'Routes',
          color: const Color(0xff3b9dff),
          value: state.showRoutes,
          onChanged: controller.toggleRoutes,
        ),
        _LayerToggle(
          label: 'Reservations',
          color: const Color(0xff35c57a),
          value: state.showReservations,
          onChanged: controller.toggleReservations,
        ),
        _LayerToggle(
          label: 'Battery',
          color: const Color(0xff00bfa6),
          value: state.showBattery,
          onChanged: controller.toggleBattery,
        ),
        _LayerToggle(
          label: 'Queues',
          color: const Color(0xfff59a32),
          value: state.showStationQueues,
          onChanged: controller.toggleStationQueues,
        ),
      ],
    );
  }
}

class _MapFocusToggle extends StatelessWidget {
  const _MapFocusToggle({
    required this.value,
    required this.onPressed,
  });

  final bool value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: value
          ? 'Show metrics, event log, and run summary'
          : 'Focus the warehouse map',
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(
          value ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
          size: 18,
        ),
        label: Text(value ? 'Exit Focus' : 'Focus Map'),
        style: OutlinedButton.styleFrom(
          backgroundColor:
              value ? const Color(0xff24313a) : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          minimumSize: const Size(0, 34),
        ),
      ),
    );
  }
}

class _LayerToggle extends StatelessWidget {
  const _LayerToggle({
    required this.label,
    required this.color,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label map layer',
      button: true,
      toggled: value,
      child: Tooltip(
        message: value ? 'Hide $label layer' : 'Show $label layer',
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: value
                  ? color.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: value
                    ? color.withValues(alpha: 0.52)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  value
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 14,
                  color: value ? color : const Color(0xff7f8d95),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: value
                            ? const Color(0xffedf3f6)
                            : const Color(0xff9ba8b0),
                        fontWeight: FontWeight.w800,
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

class _WarehouseMapControls extends StatelessWidget {
  const _WarehouseMapControls({
    required this.zoomPercent,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFit,
    required this.onCenterSelected,
  });

  final int zoomPercent;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFit;
  final VoidCallback? onCenterSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff10191e).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MapControlButton(
                tooltip: 'Zoom out',
                semanticsLabel: 'Zoom out warehouse map',
                icon: Icons.remove_rounded,
                onPressed: onZoomOut,
              ),
              SizedBox(
                width: 52,
                child: Text(
                  '$zoomPercent%',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: const Color(0xffd8e2e6),
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              _MapControlButton(
                tooltip: 'Zoom in',
                semanticsLabel: 'Zoom in warehouse map',
                icon: Icons.add_rounded,
                onPressed: onZoomIn,
              ),
            ],
          ),
          Container(
            width: 160,
            height: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MapControlButton(
                tooltip: 'Fit warehouse',
                semanticsLabel: 'Fit warehouse map',
                icon: Icons.fit_screen_rounded,
                onPressed: onFit,
              ),
              _MapControlButton(
                tooltip: 'Centre selected robot',
                semanticsLabel: 'Centre selected robot on map',
                icon: Icons.center_focus_strong_rounded,
                onPressed: onCenterSelected,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.tooltip,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final String semanticsLabel;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: onPressed != null,
      child: Tooltip(
        message: tooltip,
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          style: IconButton.styleFrom(
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
            foregroundColor: const Color(0xffc5d0d6),
            disabledForegroundColor: const Color(0xff58656d),
            hoverColor: const Color(0xff1d2a31),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedMapStatus extends StatelessWidget {
  const _SelectedMapStatus({required this.robot});

  final Robot robot;

  @override
  Widget build(BuildContext context) {
    final task = robot.currentTaskId ?? 'no task';
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xff10191e).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Text(
        '${robot.id} \u2022 ${_robotStateLabel(robot.state)} \u2022 $task',
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: const Color(0xffedf3f6),
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _BottomDashboardPanels extends StatelessWidget {
  const _BottomDashboardPanels({
    required this.state,
    required this.eventLogCollapsed,
    required this.runSummaryCollapsed,
    required this.onToggleEventLog,
    required this.onToggleRunSummary,
  });

  final SimulationState state;
  final bool eventLogCollapsed;
  final bool runSummaryCollapsed;
  final VoidCallback onToggleEventLog;
  final VoidCallback onToggleRunSummary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final expandedHeight = constraints.maxWidth < 860 ? 170.0 : 184.0;
        final collapsedHeight = 42.0;
        if (constraints.maxWidth < 860) {
          final height = (eventLogCollapsed ? collapsedHeight : expandedHeight) +
              (runSummaryCollapsed ? collapsedHeight : expandedHeight) +
              10;
          return SizedBox(
            height: height,
            child: Column(
              children: [
                SizedBox(
                  height:
                      eventLogCollapsed ? collapsedHeight : expandedHeight,
                  child: _EventLogPanel(
                    state: state,
                    collapsed: eventLogCollapsed,
                    onToggleCollapsed: onToggleEventLog,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height:
                      runSummaryCollapsed ? collapsedHeight : expandedHeight,
                  child: _RunSummaryPanel(
                    state: state,
                    collapsed: runSummaryCollapsed,
                    onToggleCollapsed: onToggleRunSummary,
                  ),
                ),
              ],
            ),
          );
        }
        final height = eventLogCollapsed && runSummaryCollapsed
            ? collapsedHeight
            : expandedHeight;
        return SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: SizedBox(
                  height:
                      eventLogCollapsed ? collapsedHeight : expandedHeight,
                  child: _EventLogPanel(
                    state: state,
                    collapsed: eventLogCollapsed,
                    onToggleCollapsed: onToggleEventLog,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: SizedBox(
                  height:
                      runSummaryCollapsed ? collapsedHeight : expandedHeight,
                  child: _RunSummaryPanel(
                    state: state,
                    collapsed: runSummaryCollapsed,
                    onToggleCollapsed: onToggleRunSummary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AnimatedInspectorSlot extends StatelessWidget {
  const _AnimatedInspectorSlot({
    required this.width,
    required this.visible,
    required this.child,
  });

  final double width;
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: visible ? 215 : 175);
    return TweenAnimationBuilder<double>(
      duration: duration,
      curve: Curves.easeOutCubic,
      tween: Tween<double>(
        begin: 0,
        end: visible ? 1 : 0,
      ),
      builder: (context, value, child) {
        return ClipRect(
          child: SizedBox(
            width: (width + 12) * value,
            child: Align(
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset((1 - value) * 22, 0),
                  child: SizedBox(width: width, child: child),
                ),
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _ResizableInspectorShell extends StatelessWidget {
  const _ResizableInspectorShell({
    required this.child,
    required this.onDrag,
  });

  final Widget child;
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (details) {
              onDrag(details.delta.dx);
            },
            child: Container(
              width: 10,
              color: Colors.transparent,
              alignment: Alignment.center,
              child: Container(
                width: 1,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _RobotInspectorDrawer extends StatelessWidget {
  const _RobotInspectorDrawer({
    required this.controller,
    required this.onClose,
  });

  final RoboRouteController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final state = controller.simulation;
    final robot = state.selectedRobot;
    final contentDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 140);
    return DefaultTabController(
      length: 3,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xff0f171c),
          border: Border(
            left: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
          ),
        ),
        child: AnimatedSwitcher(
          duration: contentDuration,
          child: robot == null
              ? _EmptyInspector(
                  key: const ValueKey('empty-inspector'),
                  onClose: onClose,
                )
              : Column(
                  key: ValueKey(robot.id),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _InspectorHeader(
                      robot: robot,
                      onClose: onClose,
                    ),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    const TabBar(
                      indicatorColor: Color(0xff9aaab5),
                      indicatorSize: TabBarIndicatorSize.label,
                      labelColor: Color(0xfff1f5f7),
                      unselectedLabelColor: Color(0xff8f9da5),
                      tabs: [
                        Tab(text: 'Overview'),
                        Tab(text: 'Route'),
                        Tab(text: 'Diagnostics'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _InspectorOverview(robot: robot),
                          _InspectorRoute(robot: robot),
                          _InspectorDiagnostics(robot: robot),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _InspectorHeader extends StatelessWidget {
  const _InspectorHeader({
    required this.robot,
    required this.onClose,
  });

  final Robot robot;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final statusColor = _robotStateColor(robot.state);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 10, 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xff1a252b),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              size: 21,
              color: Color(0xffdbe5ea),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _robotDisplayId(robot),
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: const Color(0xfff2f6f8),
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _robotStateLabel(robot.state),
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: const Color(0xffaebbc3),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close inspector',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _InspectorOverview extends StatelessWidget {
  const _InspectorOverview({required this.robot});

  final Robot robot;

  @override
  Widget build(BuildContext context) {
    final batteryPct = _batteryFraction(robot);
    final destination = robot.route.isEmpty ? null : robot.route.last;
    return _InspectorBody(
      children: [
        _InspectorSection(
          title: 'Robot Summary',
          rows: [
            _InspectorRow(label: 'Robot ID', value: robot.id),
            const _InspectorRow(label: 'Model', value: _unavailable),
            _InspectorRow(label: 'Status', value: _robotStateLabel(robot.state)),
            _InspectorRow(
              label: 'Current task',
              value: robot.currentTaskId ?? 'None',
            ),
            _InspectorRow(label: 'Cargo', value: robot.carriedCargoId ?? 'None'),
          ],
        ),
        _InspectorDivider(),
        _InspectorSection(
          title: 'Movement and Power',
          rows: [
            _InspectorRow(
              label: 'Position',
              value: 'x ${robot.position.x}, y ${robot.position.y}',
            ),
            _InspectorRow(
              label: 'Speed',
              value: '${_robotSpeed(robot).toStringAsFixed(0)} cell/tick',
            ),
            const _InspectorRow(label: 'Heading', value: _unavailable),
            _InspectorRow(
              label: 'Battery',
              value: '${(batteryPct * 100).toStringAsFixed(0)}%',
              progress: batteryPct,
              progressColor: _batteryColor(robot),
            ),
            _InspectorRow(
              label: 'Destination',
              value: destination == null
                  ? _unavailable
                  : 'x ${destination.x}, y ${destination.y}',
            ),
            _InspectorRow(
              label: 'Waypoints left',
              value: robot.route.length.toString(),
            ),
          ],
        ),
      ],
    );
  }
}

class _InspectorRoute extends StatelessWidget {
  const _InspectorRoute({required this.robot});

  final Robot robot;

  @override
  Widget build(BuildContext context) {
    final next = robot.route.isEmpty ? null : robot.route.first;
    final target = robot.route.isEmpty ? null : robot.route.last;
    return _InspectorBody(
      children: [
        _InspectorSection(
          title: 'Route',
          rows: [
            _InspectorRow(
              label: 'Next cell',
              value: next == null ? 'Holding position' : 'x ${next.x}, y ${next.y}',
            ),
            _InspectorRow(
              label: 'Target cell',
              value:
                  target == null ? 'No target' : 'x ${target.x}, y ${target.y}',
            ),
            _InspectorRow(
              label: 'Distance',
              value: '${robot.totalTravelledDistance.toStringAsFixed(0)} m',
            ),
            _InspectorRow(
              label: 'Traffic wait',
              value: '${robot.waitingTicks} ticks',
            ),
          ],
        ),
        _InspectorDivider(),
        _InspectorSection(
          title: 'Assignment',
          rows: [
            _InspectorRow(label: 'Cargo', value: robot.carriedCargoId ?? 'None'),
            _InspectorRow(
              label: 'Charger',
              value: robot.assignedChargerId ?? 'None',
            ),
          ],
        ),
      ],
    );
  }
}

class _InspectorDiagnostics extends StatelessWidget {
  const _InspectorDiagnostics({required this.robot});

  final Robot robot;

  @override
  Widget build(BuildContext context) {
    return _InspectorBody(
      children: [
        _InspectorSection(
          title: 'Diagnostics',
          rows: [
            _InspectorRow(
              label: 'Temperature',
              value: _unavailable,
            ),
            const _InspectorRow(label: 'Connection', value: _unavailable),
            _InspectorRow(
              label: 'Energy used',
              value: robot.totalEnergyConsumed.toStringAsFixed(1),
            ),
            _InspectorRow(
              label: 'Completed tasks',
              value: robot.completedTaskCount.toString(),
            ),
          ],
        ),
        _InspectorDivider(),
        _InspectorSection(
          title: 'Utilisation',
          rows: [
            _InspectorRow(
              label: 'Loaded travel',
              value: robot.loadedTravelledDistance.toStringAsFixed(0),
            ),
            _InspectorRow(
              label: 'Empty travel',
              value: robot.emptyTravelledDistance.toStringAsFixed(0),
            ),
          ],
        ),
      ],
    );
  }
}

class _InspectorBody extends StatelessWidget {
  const _InspectorBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
      children: children,
    );
  }
}

class _InspectorSection extends StatelessWidget {
  const _InspectorSection({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: const Color(0xff8f9da5),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
        ),
        const SizedBox(height: 12),
        ...rows,
      ],
    );
  }
}

class _InspectorDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
    );
  }
}

class _InspectorRow extends StatelessWidget {
  const _InspectorRow({
    required this.label,
    required this.value,
    this.progress,
    this.progressColor,
  });

  final String label;
  final String value;
  final double? progress;
  final Color? progressColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 118,
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: const Color(0xff9aa8af),
                        letterSpacing: 0,
                      ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xffedf3f6),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1).toDouble(),
                minHeight: 5,
                color: progressColor ?? const Color(0xff8fa1ad),
                backgroundColor: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyInspector extends StatelessWidget {
  const _EmptyInspector({
    required this.onClose,
    super.key,
  });

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 10, 14),
          child: Row(
            children: [
              const Icon(Icons.smart_toy_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No robot selected',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'Close inspector',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
        const Expanded(
          child: Center(child: Text('Select a robot on the map.')),
        ),
      ],
    );
  }
}

String _robotDisplayId(Robot robot) {
  return robot.id;
}

String _robotStateLabel(RobotState state) {
  return switch (state) {
    RobotState.idle => 'Idle',
    RobotState.returningToBase => 'Returning to base',
    RobotState.movingToPickup => 'Moving to pickup',
    RobotState.loading => 'Loading cargo',
    RobotState.movingToDestination => 'Active',
    RobotState.unloading => 'Unloading cargo',
    RobotState.movingToCharger => 'Moving to charger',
    RobotState.waitingForCharger => 'Waiting for charger',
    RobotState.charging => 'Charging',
    RobotState.waitingForPath => 'Waiting for route',
    RobotState.emergencyStop => 'Emergency stop',
  };
}

Color _robotStateColor(RobotState state) {
  return switch (state) {
    RobotState.charging ||
    RobotState.movingToCharger ||
    RobotState.movingToDestination ||
    RobotState.movingToPickup =>
      const Color(0xff43c78a),
    RobotState.emergencyStop => const Color(0xffd8614f),
    RobotState.waitingForPath || RobotState.waitingForCharger =>
      const Color(0xffd6a451),
    _ => const Color(0xff8fa1ad),
  };
}

double _batteryFraction(Robot robot) {
  return (robot.battery / robot.energyCapacity).clamp(0, 1).toDouble();
}

Color _batteryColor(Robot robot) {
  final pct = _batteryFraction(robot);
  if (pct < 0.2) {
    return const Color(0xffd8614f);
  }
  if (pct < 0.45) {
    return const Color(0xffd6a451);
  }
  return const Color(0xff43c78a);
}

double _robotSpeed(Robot robot) {
  return switch (robot.state) {
    RobotState.movingToPickup ||
    RobotState.movingToDestination ||
    RobotState.movingToCharger ||
    RobotState.returningToBase =>
      1.0,
    _ => 0.0,
  };
}

class _EventLogPanel extends StatelessWidget {
  const _EventLogPanel({
    required this.state,
    required this.collapsed,
    required this.onToggleCollapsed,
  });

  final SimulationState state;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  @override
  Widget build(BuildContext context) {
    final events = state.events.reversed.toList();
    final previewEvents = events.take(5).toList();
    if (collapsed) {
      return _CollapsedPanelStrip(
        title: 'Event Log',
        detail: '${events.length} events',
        latest: events.isEmpty ? 'No events yet' : events.first.message,
        onExpand: onToggleCollapsed,
      );
    }
    return AppPanel(
      title: 'Event Log',
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: events.isEmpty
                ? null
                : () {
                    showDialog<void>(
                      context: context,
                      builder: (_) => _EventLogDialog(events: events),
                    );
                  },
            child: const Text('View all'),
          ),
          IconButton(
            tooltip: 'Collapse event log',
            onPressed: onToggleCollapsed,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
            style: IconButton.styleFrom(
              fixedSize: const Size(30, 30),
              minimumSize: const Size(30, 30),
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      expandChild: true,
      child: previewEvents.isEmpty
          ? const _PanelEmptyState(
              title: 'No events yet.',
              subtitle: 'Start or step the simulation to create events.',
            )
          : Column(
              children: [
                const _EventLogHeaderRow(),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.separated(
                    itemCount: previewEvents.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 5),
                    itemBuilder: (context, index) {
                      return _EventLogRow(event: previewEvents[index]);
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _CollapsedPanelStrip extends StatelessWidget {
  const _CollapsedPanelStrip({
    required this.title,
    required this.detail,
    required this.latest,
    required this.onExpand,
  });

  final String title;
  final String detail;
  final String latest;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xff10191e),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onExpand,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
          ),
          child: Row(
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: const Color(0xfff5f9fb),
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(width: 10),
              Text(
                detail,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: const Color(0xff8f9da5),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  latest,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xffb8c5cb),
                      ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventLogDialog extends StatelessWidget {
  const _EventLogDialog({required this.events});

  final List<SimulationEvent> events;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Event Log'),
      content: SizedBox(
        width: 720,
        height: 480,
        child: ListView.separated(
          itemCount: events.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: _EventLogRow(event: events[index]),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _EventLogRow extends StatelessWidget {
  const _EventLogRow({required this.event});

  final SimulationEvent event;

  @override
  Widget build(BuildContext context) {
    final color = _eventColor(event.type);
    final entity = _eventEntity(event.message);
    return Tooltip(
      message: event.message,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                'T+${event.tick.toString().padLeft(4, '0')}',
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: const Color(0xff9aa8af),
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 78,
              child: Text(
                entity,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: const Color(0xffedf3f6),
                      fontWeight: FontWeight.w900,
                    ),
              ),
            ),
            Expanded(
              child: Text(
                _eventMessageWithoutEntity(event.message, entity),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xffd9e2e6),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventLogHeaderRow extends StatelessWidget {
  const _EventLogHeaderRow();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: const Color(0xff7f8d95),
          fontWeight: FontWeight.w900,
          letterSpacing: 0.7,
        );
    return Row(
      children: [
        SizedBox(width: 64, child: Text('TIME', style: style)),
        const SizedBox(width: 18),
        SizedBox(width: 78, child: Text('ENTITY', style: style)),
        Expanded(child: Text('EVENT', style: style)),
      ],
    );
  }
}

class _RunSummaryPanel extends StatelessWidget {
  const _RunSummaryPanel({
    required this.state,
    required this.collapsed,
    required this.onToggleCollapsed,
  });

  final SimulationState state;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  @override
  Widget build(BuildContext context) {
    final modeLabel = _runSummaryModeLabel(state);
    if (collapsed) {
      return _CollapsedPanelStrip(
        title: 'Run Summary',
        detail: modeLabel,
        latest: state.tick == 0
            ? 'Run metrics unavailable'
            : '${state.metrics.completedTransportTasks} tasks completed',
        onExpand: onToggleCollapsed,
      );
    }
    return AppPanel(
      title: 'Run Summary',
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            modeLabel,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xff9ba8b0),
                  fontWeight: FontWeight.w800,
                ),
          ),
          IconButton(
            tooltip: 'Collapse run summary',
            onPressed: onToggleCollapsed,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
            style: IconButton.styleFrom(
              fixedSize: const Size(30, 30),
              minimumSize: const Size(30, 30),
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      expandChild: true,
      child: state.tick == 0
          ? const _PanelEmptyState(
              title: 'Run metrics unavailable.',
              subtitle: 'Start or step the simulation to collect run data.',
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: _runSummaryRows(state)
                  .map((value) => _RunSummaryMetricRow(value: value))
                  .toList(),
            ),
    );
  }
}

String _runSummaryModeLabel(SimulationState state) {
  if (state.tick == 0) {
    return 'Ready';
  }
  if (state.tick >= state.scenario.config.simulationDuration) {
    return 'Completed';
  }
  if (state.isRunning) {
    return 'Live';
  }
  return 'Paused';
}

class _FocusMapStatusStrip extends StatelessWidget {
  const _FocusMapStatusStrip({
    required this.state,
    required this.zoomPercent,
  });

  final SimulationState state;
  final int zoomPercent;

  @override
  Widget build(BuildContext context) {
    final selected = state.selectedRobot;
    final layers = [
      if (state.showRoutes) 'Routes',
      if (state.showReservations) 'Reservations',
      if (state.showBattery) 'Battery',
      if (state.showStationQueues) 'Queues',
    ].join(', ');
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xff10191e),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.fullscreen_rounded,
            size: 18,
            color: Color(0xff8fa1ad),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${selected?.id ?? 'No robot selected'}  |  Tick ${state.tick}  |  Zoom $zoomPercent%  |  Layers: ${layers.isEmpty ? 'none' : layers}',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: const Color(0xffc3d0d6),
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'F or Esc exits focus',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xff8f9da5),
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _RunSummaryMetric {
  const _RunSummaryMetric({
    required this.label,
    required this.display,
    required this.color,
    this.progress,
  });

  final String label;
  final String display;
  final Color color;
  final double? progress;
}

class _RunSummaryMetricRow extends StatelessWidget {
  const _RunSummaryMetricRow({required this.value});

  final _RunSummaryMetric value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 116,
          child: Text(
            value.label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xffb8c5cb),
                ),
          ),
        ),
        Expanded(
          child: value.progress == null
              ? Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: value.progress!.clamp(0, 1).toDouble(),
                    minHeight: 6,
                    color: value.color,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 128,
          child: Text(
            value.display,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xfff6fbfd),
                  fontWeight: FontWeight.w900,
                ),
          ),
        ),
      ],
    );
  }
}

class _PanelEmptyState extends StatelessWidget {
  const _PanelEmptyState({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xffedf3f6),
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xff8f9da5),
                ),
          ),
        ],
      ),
    );
  }
}

List<_RunSummaryMetric> _runSummaryRows(SimulationState state) {
  final metrics = state.metrics;
  final totalCargo = math.max(1, state.cargo.length);
  final utilisation = metrics.utilisationFor(
    state.scenario.config.robotCount,
    state.tick,
  );
  return [
    _RunSummaryMetric(
      label: 'Throughput',
      display: '${metrics.completedTransportTasks} tasks',
      color: const Color(0xff35c57a),
    ),
    _RunSummaryMetric(
      label: 'Task Completion',
      progress: metrics.completedCargoItems / totalCargo,
      display:
          '${(metrics.completedCargoItems / totalCargo * 100).toStringAsFixed(0)}%',
      color: const Color(0xff3b9dff),
    ),
    _RunSummaryMetric(
      label: 'Energy Usage',
      display: metrics.totalEnergyConsumed.toStringAsFixed(1),
      color: const Color(0xfff59a32),
    ),
    _RunSummaryMetric(
      label: 'Robot Utilisation',
      progress: utilisation,
      display: '${(utilisation * 100).toStringAsFixed(0)}%',
      color: const Color(0xff9867e8),
    ),
    _RunSummaryMetric(
      label: 'Charger Use',
      display:
          '${metrics.chargerOccupiedTicks} ticks / ${metrics.chargerQueueTicks} queued',
      color: const Color(0xff16a7b8),
    ),
  ];
}

Color _eventColor(SimulationEventType type) {
  return switch (type) {
    SimulationEventType.emergencyStop ||
    SimulationEventType.routeBlocked =>
      const Color(0xffe26464),
    SimulationEventType.chargingStarted ||
    SimulationEventType.chargingCompleted =>
      const Color(0xff35c57a),
    SimulationEventType.taskCreated ||
    SimulationEventType.taskAssigned =>
      const Color(0xff3b9dff),
    SimulationEventType.cargoCreated => const Color(0xfff59a32),
    _ => const Color(0xff9867e8),
  };
}

String _eventEntity(String message) {
  final match = RegExp(r'(R-\d+|T-[\w-]+|C-[\w-]+)').firstMatch(message);
  return match?.group(1) ?? '-';
}

String _eventMessageWithoutEntity(String message, String entity) {
  if (entity == '-') {
    return message;
  }
  return message.replaceFirst(entity, '').trimLeft();
}
