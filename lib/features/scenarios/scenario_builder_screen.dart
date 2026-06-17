import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/robo_route_controller.dart';
import '../../shared/widgets/app_panel.dart';
import 'manual_scenario_templates.dart';
import 'scenario_models.dart';
import 'warehouse_map_editor.dart';

class ScenarioBuilderScreen extends StatefulWidget {
  const ScenarioBuilderScreen({
    required this.controller,
    super.key,
  });

  final RoboRouteController controller;

  @override
  State<ScenarioBuilderScreen> createState() => _ScenarioBuilderScreenState();
}

class _ScenarioBuilderScreenState extends State<ScenarioBuilderScreen> {
  late ScenarioConfig _draftConfig;
  late WarehouseLayout _draftLayout;
  final _undoStack = <_EditorSnapshot>[];
  final _redoStack = <_EditorSnapshot>[];
  bool _modified = false;
  bool _showGrid = true;
  bool _showValidation = false;
  GridPoint? _selectedPoint;

  @override
  void initState() {
    super.initState();
    _draftConfig = widget.controller.config.copyWith(
      shelfDensity: 0,
      temporaryObstacleProbability: 0,
    );
    _draftLayout = widget.controller.scenario.layout;
  }

  @override
  Widget build(BuildContext context) {
    final validation = _validateScenario(_draftConfig, _draftLayout);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1320;
          final content = wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 320,
                      child: _ScenarioSettingsPanel(
                        config: _draftConfig,
                        showGrid: _showGrid,
                        onGridVisibilityChanged: (value) {
                          setState(() => _showGrid = value);
                        },
                        onConfigChanged: _updateConfig,
                        onResize: _resizeDraft,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _WarehouseEditorPanel(
                        layout: _draftLayout,
                        showGrid: _showGrid,
                        selectedPoint: _selectedPoint,
                        onSelectionChanged: _selectPoint,
                        onChanged: _updateLayout,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 320,
                      child: _ScenarioSummaryPanel(
                        config: _draftConfig,
                        layout: _draftLayout,
                        validation: validation,
                        showValidation: _showValidation,
                        selectedPoint: _selectedPoint,
                        onDeleteSelection: _selectedPoint == null
                            ? null
                            : _deleteSelection,
                        onDuplicateSelection: _canDuplicateSelection()
                            ? _duplicateSelection
                            : null,
                      ),
                    ),
                  ],
                )
              : ListView(
                  children: [
                    _WarehouseEditorPanel(
                      layout: _draftLayout,
                      showGrid: _showGrid,
                      selectedPoint: _selectedPoint,
                      onSelectionChanged: _selectPoint,
                      height: 520,
                      onChanged: _updateLayout,
                    ),
                    const SizedBox(height: 12),
                    _ScenarioSettingsPanel(
                      config: _draftConfig,
                      showGrid: _showGrid,
                      onGridVisibilityChanged: (value) {
                        setState(() => _showGrid = value);
                      },
                      onConfigChanged: _updateConfig,
                      onResize: _resizeDraft,
                    ),
                    const SizedBox(height: 12),
                    _ScenarioSummaryPanel(
                      config: _draftConfig,
                      layout: _draftLayout,
                      validation: validation,
                      showValidation: _showValidation,
                      selectedPoint: _selectedPoint,
                      onDeleteSelection: _selectedPoint == null
                          ? null
                          : _deleteSelection,
                      onDuplicateSelection:
                          _canDuplicateSelection() ? _duplicateSelection : null,
                    ),
                  ],
                );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ScenarioWorkspaceHeader(
                config: _draftConfig,
                modified: _modified,
                canUndo: _undoStack.isNotEmpty,
                canRedo: _redoStack.isNotEmpty,
                validation: validation,
                onNew: _showNewWarehouseDialog,
                onImport: _showImportDialog,
                onExport: _exportScenario,
                onUndo: _undoStack.isEmpty ? null : _undo,
                onRedo: _redoStack.isEmpty ? null : _redo,
                onValidate: _validateNow,
                onRun: validation.hasErrors ? null : _runScenario,
              ),
              const SizedBox(height: 14),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }

  void _recordUndo() {
    _undoStack.add(_EditorSnapshot(_draftConfig, _draftLayout));
    if (_undoStack.length > 80) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _updateConfig(ScenarioConfig config) {
    _recordUndo();
    setState(() {
      _draftConfig = config.copyWith(
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      );
      _modified = true;
    });
  }

  void _updateLayout(WarehouseLayout layout) {
    _recordUndo();
    setState(() {
      _draftLayout = layout;
      if (_selectedPoint != null && !layout.isInside(_selectedPoint!)) {
        _selectedPoint = null;
      }
      _draftConfig = _draftConfig.copyWith(
        width: layout.width,
        height: layout.height,
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      );
      _modified = true;
    });
  }

  void _selectPoint(GridPoint? point) {
    setState(() => _selectedPoint = point);
  }

  void _deleteSelection() {
    final point = _selectedPoint;
    if (point == null || !_draftLayout.isInside(point)) {
      return;
    }
    _recordUndo();
    final nextLayout = withPreviewShelfStorageSlots(
      _draftLayout.copyWith(
        shelves: {..._draftLayout.shelves}..remove(point),
        temporaryObstacles: {..._draftLayout.temporaryObstacles}..remove(point),
        stations: _draftLayout.stations
            .where((station) => station.position != point)
            .toList(),
        parkingPoints: _draftLayout.parkingPoints
            .where((parking) => parking != point)
            .toList(),
      ),
    );
    setState(() {
      _draftLayout = nextLayout;
      _selectedPoint = null;
      _modified = true;
    });
  }

  bool _canDuplicateSelection() {
    final point = _selectedPoint;
    if (point == null) {
      return false;
    }
    final selection = _SelectionInfo.fromLayout(_draftLayout, point);
    return selection.kind == _SelectionKind.shelf ||
        selection.kind == _SelectionKind.obstacle ||
        selection.kind == _SelectionKind.robotBase;
  }

  void _duplicateSelection() {
    final point = _selectedPoint;
    if (point == null) {
      return;
    }
    final selection = _SelectionInfo.fromLayout(_draftLayout, point);
    final target = _nearestOpenCell(_draftLayout, point);
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No open nearby cell for duplicate.')),
      );
      return;
    }

    _recordUndo();
    var shelves = {..._draftLayout.shelves};
    var temporaryObstacles = {..._draftLayout.temporaryObstacles};
    var parkingPoints = [..._draftLayout.parkingPoints];
    switch (selection.kind) {
      case _SelectionKind.shelf:
        shelves.add(target);
        break;
      case _SelectionKind.obstacle:
        temporaryObstacles.add(target);
        break;
      case _SelectionKind.robotBase:
        parkingPoints.add(target);
        break;
      case _SelectionKind.station:
      case _SelectionKind.empty:
        return;
    }
    final nextLayout = withPreviewShelfStorageSlots(
      _draftLayout.copyWith(
        shelves: shelves,
        temporaryObstacles: temporaryObstacles,
        parkingPoints: parkingPoints,
      ),
    );
    setState(() {
      _draftLayout = nextLayout;
      _selectedPoint = target;
      _modified = true;
    });
  }

  void _resizeDraft(int width, int height) {
    final nextWidth = width.clamp(8, 80).toInt();
    final nextHeight = height.clamp(8, 60).toInt();
    if (nextWidth == _draftLayout.width && nextHeight == _draftLayout.height) {
      return;
    }

    final removed = _countRemovedByResize(_draftLayout, nextWidth, nextHeight);
    _recordUndo();
    final resized = _clipLayoutToSize(_draftLayout, nextWidth, nextHeight);
    setState(() {
      _draftLayout = resized;
      if (_selectedPoint != null && !resized.isInside(_selectedPoint!)) {
        _selectedPoint = null;
      }
      _draftConfig = _draftConfig.copyWith(
        width: nextWidth,
        height: nextHeight,
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      );
      _modified = true;
    });
    if (removed > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Resized map and removed $removed objects.')),
      );
    }
  }

  void _undo() {
    if (_undoStack.isEmpty) {
      return;
    }
    final previous = _undoStack.removeLast();
    _redoStack.add(_EditorSnapshot(_draftConfig, _draftLayout));
    setState(() {
      _draftConfig = previous.config;
      _draftLayout = previous.layout;
      if (_selectedPoint != null && !previous.layout.isInside(_selectedPoint!)) {
        _selectedPoint = null;
      }
      _modified = true;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) {
      return;
    }
    final next = _redoStack.removeLast();
    _undoStack.add(_EditorSnapshot(_draftConfig, _draftLayout));
    setState(() {
      _draftConfig = next.config;
      _draftLayout = next.layout;
      if (_selectedPoint != null && !next.layout.isInside(_selectedPoint!)) {
        _selectedPoint = null;
      }
      _modified = true;
    });
  }

  void _validateNow() {
    setState(() => _showValidation = true);
    final validation = _validateScenario(_draftConfig, _draftLayout);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          validation.hasErrors
              ? '${validation.errors.length} blocking issue(s) found.'
              : validation.warnings.isEmpty
                  ? 'Scenario is ready to run.'
                  : '${validation.warnings.length} warning(s) found.',
        ),
      ),
    );
  }

  Future<void> _runScenario() async {
    final validation = _validateScenario(_draftConfig, _draftLayout);
    setState(() => _showValidation = true);
    if (validation.hasErrors) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(validation.errors.first.description)),
      );
      return;
    }
    if (validation.warnings.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('Run With Warnings?'),
            content: Text(
              validation.warnings.map((issue) => issue.description).join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Run Scenario'),
              ),
            ],
          );
        },
      );
      if (proceed != true) {
        return;
      }
    }
    widget.controller.runManualScenario(
      config: _draftConfig,
      layout: _draftLayout,
    );
    setState(() => _modified = false);
  }

  Future<void> _exportScenario() async {
    await widget.controller.exportDraftScenario(
      config: _draftConfig,
      layout: _draftLayout,
    );
    if (!mounted) {
      return;
    }
    setState(() => _modified = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.controller.notice ?? 'Scenario exported.')),
    );
  }

  Future<void> _showImportDialog() async {
    final textController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Import Manual Scenario JSON'),
          content: SizedBox(
            width: 620,
            child: TextField(
              controller: textController,
              minLines: 10,
              maxLines: 18,
              decoration: const InputDecoration(
                hintText: 'Paste exported RoboRoute scenario JSON here',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(textController.text),
              icon: const Icon(Icons.file_open_rounded),
              label: const Text('Import'),
            ),
          ],
        );
      },
    );
    textController.dispose();
    if (result == null || result.trim().isEmpty) {
      return;
    }
    try {
      final decoded = jsonDecode(result) as Map<String, Object?>;
      final scenario = WarehouseScenario.fromJson(decoded);
      _recordUndo();
      setState(() {
        _draftConfig = scenario.config.copyWith(
          shelfDensity: 0,
          temporaryObstacleProbability: 0,
        );
        _draftLayout = scenario.layout;
        _selectedPoint = null;
        _modified = true;
      });
      messenger.showSnackBar(
        SnackBar(content: Text('Imported ${scenario.config.name}.')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Import failed: $error')),
      );
    }
  }

  Future<void> _showNewWarehouseDialog() async {
    final currentName = _draftConfig.name;
    final nameController = TextEditingController(text: currentName);
    final widthController = TextEditingController(text: '${_draftLayout.width}');
    final heightController =
        TextEditingController(text: '${_draftLayout.height}');
    var template = ManualTemplate.blank;
    final result = await showDialog<_NewWarehouseResult>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Create New Warehouse'),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Warehouse name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: widthController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Grid width',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: heightController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Grid height',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<ManualTemplate>(
                      segments: [
                        for (final value in ManualTemplate.values)
                          ButtonSegment(
                            value: value,
                            label: Text(value.label),
                          ),
                      ],
                      selected: {template},
                      onSelectionChanged: (selection) {
                        setDialogState(() => template = selection.first);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final width = int.tryParse(widthController.text.trim());
                    final height = int.tryParse(heightController.text.trim());
                    final name = nameController.text.trim();
                    if (name.isEmpty || width == null || height == null) {
                      return;
                    }
                    Navigator.of(context).pop(
                      _NewWarehouseResult(
                        name: name,
                        width: width.clamp(8, 80).toInt(),
                        height: height.clamp(8, 60).toInt(),
                        template: template,
                      ),
                    );
                  },
                  child: const Text('Create Warehouse'),
                ),
              ],
            );
          },
        );
      },
    );
    nameController.dispose();
    widthController.dispose();
    heightController.dispose();
    if (result == null) {
      return;
    }
    _recordUndo();
    final layout = createManualTemplateLayout(
      template: result.template,
      width: result.width,
      height: result.height,
    );
    setState(() {
      _draftLayout = layout;
      _draftConfig = _draftConfig.copyWith(
        name: result.name,
        width: layout.width,
        height: layout.height,
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      );
      _selectedPoint = null;
      _modified = true;
      _showValidation = false;
    });
  }
}

class _ScenarioWorkspaceHeader extends StatelessWidget {
  const _ScenarioWorkspaceHeader({
    required this.config,
    required this.modified,
    required this.canUndo,
    required this.canRedo,
    required this.validation,
    required this.onNew,
    required this.onImport,
    required this.onExport,
    required this.onUndo,
    required this.onRedo,
    required this.onValidate,
    required this.onRun,
  });

  final ScenarioConfig config;
  final bool modified;
  final bool canUndo;
  final bool canRedo;
  final _ScenarioValidation validation;
  final VoidCallback onNew;
  final VoidCallback onImport;
  final VoidCallback onExport;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback onValidate;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scenario Builder',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: const Color(0xfff7fbfd),
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Design and validate a custom warehouse scenario.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xff9ba8b0),
                    ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ScenarioStatusPill(
                    icon: Icons.warehouse_rounded,
                    label: config.name,
                    color: const Color(0xff8fb0ff),
                  ),
                  _ScenarioStatusPill(
                    icon: modified
                        ? Icons.edit_note_rounded
                        : Icons.check_circle_rounded,
                    label: modified ? 'Modified draft' : 'Saved draft',
                    color: modified
                        ? const Color(0xffe7af45)
                        : const Color(0xff35c57a),
                  ),
                  _ScenarioStatusPill(
                    icon: validation.hasErrors
                        ? Icons.error_rounded
                        : Icons.task_alt_rounded,
                    label: validation.hasErrors
                        ? '${validation.errors.length} errors'
                        : 'Ready to run',
                    color: validation.hasErrors
                        ? const Color(0xffe26464)
                        : const Color(0xff35c57a),
                  ),
                ],
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: onNew,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.file_open_rounded),
                label: const Text('Import'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onExport,
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Export'),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Undo',
                onPressed: canUndo ? onUndo : null,
                icon: const Icon(Icons.undo_rounded),
              ),
              IconButton(
                tooltip: 'Redo',
                onPressed: canRedo ? onRedo : null,
                icon: const Icon(Icons.redo_rounded),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onValidate,
                icon: const Icon(Icons.fact_check_rounded),
                label: const Text('Validate'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onRun,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Run Scenario'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScenarioStatusPill extends StatelessWidget {
  const _ScenarioStatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xffdce7eb),
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _ScenarioSettingsPanel extends StatelessWidget {
  const _ScenarioSettingsPanel({
    required this.config,
    required this.showGrid,
    required this.onGridVisibilityChanged,
    required this.onConfigChanged,
    required this.onResize,
  });

  final ScenarioConfig config;
  final bool showGrid;
  final ValueChanged<bool> onGridVisibilityChanged;
  final ValueChanged<ScenarioConfig> onConfigChanged;
  final void Function(int width, int height) onResize;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Settings',
      expandChild: true,
      child: ListView(
        children: [
          _SettingsSection(
            title: 'Map',
            children: [
              _IntSetting(
                label: 'Grid width',
                value: config.width,
                min: 8,
                max: 80,
                onChanged: (value) => onResize(value, config.height),
              ),
              _IntSetting(
                label: 'Grid height',
                value: config.height,
                min: 8,
                max: 60,
                onChanged: (value) => onResize(config.width, value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: config.diagonalMovement,
                title: const Text('Allow diagonal movement'),
                onChanged: (value) {
                  onConfigChanged(config.copyWith(diagonalMovement: value));
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: showGrid,
                title: const Text('Show grid'),
                onChanged: onGridVisibilityChanged,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: config.dynamicEventsEnabled,
                title: const Text('Dynamic events'),
                onChanged: (value) {
                  onConfigChanged(config.copyWith(dynamicEventsEnabled: value));
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Fleet',
            children: [
              _IntSetting(
                label: 'Robots',
                value: config.robotCount,
                min: 1,
                max: 24,
                onChanged: (value) {
                  onConfigChanged(config.copyWith(robotCount: value));
                },
              ),
              _IntSetting(
                label: 'Initial battery min',
                value: config.energy.initialBatteryMin,
                min: 10,
                max: config.energy.initialBatteryMax,
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(initialBatteryMin: value),
                    ),
                  );
                },
              ),
              _IntSetting(
                label: 'Initial battery max',
                value: config.energy.initialBatteryMax,
                min: config.energy.initialBatteryMin,
                max: 100,
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(initialBatteryMax: value),
                    ),
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Demand',
            children: [
              _IntSetting(
                label: 'Initial cargo',
                value: config.initialCargoCount,
                min: 0,
                max: 80,
                onChanged: (value) {
                  onConfigChanged(config.copyWith(initialCargoCount: value));
                },
              ),
              _IntSetting(
                label: 'Cargo arrival interval',
                value: config.cargoArrivalInterval,
                min: 4,
                max: 80,
                suffix: 'ticks',
                onChanged: (value) {
                  onConfigChanged(config.copyWith(cargoArrivalInterval: value));
                },
              ),
              _DoubleSetting(
                label: 'Urgent cargo probability',
                value: config.urgentCargoProbability,
                min: 0,
                max: 0.8,
                suffix: '%',
                scale: 100,
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(urgentCargoProbability: value),
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Energy',
            children: [
              _DoubleSetting(
                label: 'Low battery threshold',
                value: config.energy.lowBatteryThreshold,
                min: 5,
                max: 60,
                suffix: '%',
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(
                        lowBatteryThreshold: value,
                      ),
                    ),
                  );
                },
              ),
              _DoubleSetting(
                label: 'Charging speed',
                value: config.energy.chargeRate,
                min: 1,
                max: 12,
                suffix: '/tick',
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(chargeRate: value),
                    ),
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Simulation',
            initiallyExpanded: false,
            children: [
              _IntSetting(
                label: 'Duration',
                value: config.simulationDuration,
                min: 60,
                max: 3600,
                suffix: 'ticks',
                onChanged: (value) {
                  onConfigChanged(config.copyWith(simulationDuration: value));
                },
              ),
              _IntSetting(
                label: 'Speed',
                value: config.simulationSpeed,
                min: 1,
                max: 16,
                suffix: 'x',
                onChanged: (value) {
                  onConfigChanged(config.copyWith(simulationSpeed: value));
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Advanced',
            initiallyExpanded: false,
            children: [
              _DoubleSetting(
                label: 'Move cost',
                value: config.energy.moveCost,
                min: 0.1,
                max: 4,
                tooltip: 'Battery cost paid by a robot when it moves one cell.',
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(moveCost: value),
                    ),
                  );
                },
              ),
              _DoubleSetting(
                label: 'Wait cost',
                value: config.energy.waitCost,
                min: 0,
                max: 1,
                tooltip: 'Battery cost paid when a robot waits for traffic.',
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(waitCost: value),
                    ),
                  );
                },
              ),
              _DoubleSetting(
                label: 'Safety reserve',
                value: config.energy.safetyReserve,
                min: 0,
                max: 40,
                tooltip:
                    'Extra battery kept aside before accepting work or charger trips.',
                onChanged: (value) {
                  onConfigChanged(
                    config.copyWith(
                      energy: config.energy.copyWith(safetyReserve: value),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WarehouseEditorPanel extends StatelessWidget {
  const _WarehouseEditorPanel({
    required this.layout,
    required this.showGrid,
    required this.onChanged,
    required this.selectedPoint,
    required this.onSelectionChanged,
    this.height,
  });

  final WarehouseLayout layout;
  final bool showGrid;
  final ValueChanged<WarehouseLayout> onChanged;
  final GridPoint? selectedPoint;
  final ValueChanged<GridPoint?> onSelectionChanged;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Warehouse Layout',
      trailing: Text(
        '${layout.width} x ${layout.height}',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: const Color(0xff9fb0b8),
              fontWeight: FontWeight.w800,
            ),
      ),
      expandChild: true,
      child: WarehouseMapEditor(
        layout: layout,
        showGrid: showGrid,
        height: height,
        selectedPoint: selectedPoint,
        onSelectionChanged: onSelectionChanged,
        onChanged: onChanged,
      ),
    );
  }
}

class _ScenarioSummaryPanel extends StatelessWidget {
  const _ScenarioSummaryPanel({
    required this.config,
    required this.layout,
    required this.validation,
    required this.showValidation,
    required this.selectedPoint,
    required this.onDeleteSelection,
    required this.onDuplicateSelection,
  });

  final ScenarioConfig config;
  final WarehouseLayout layout;
  final _ScenarioValidation validation;
  final bool showValidation;
  final GridPoint? selectedPoint;
  final VoidCallback? onDeleteSelection;
  final VoidCallback? onDuplicateSelection;

  @override
  Widget build(BuildContext context) {
    final chargerCount = layout.stationsOfType(StationType.charging).length;
    final zones = layout.stations
        .where((station) => station.type != StationType.charging)
        .length;
    final selection = selectedPoint == null
        ? null
        : _SelectionInfo.fromLayout(layout, selectedPoint!);
    return AppPanel(
      title: 'Inspector',
      expandChild: true,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            TabBar(
              labelColor: const Color(0xfff6fbfd),
              unselectedLabelColor: const Color(0xff91a0a8),
              indicatorColor: const Color(0xff12d6b1),
              labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
              tabs: const [
                Tab(text: 'Summary'),
                Tab(text: 'Selection'),
                Tab(text: 'Validation'),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  ListView(
                    children: [
                      _SummaryGroup(
                        title: 'Warehouse',
                        rows: [
                          '${layout.width} x ${layout.height} cells',
                          '${layout.shelves.length} shelves',
                          '${layout.shelfStorageSlots.length} cargo slots',
                          '${layout.temporaryObstacles.length} obstacles',
                        ],
                      ),
                      _SummaryGroup(
                        title: 'Objects',
                        rows: [
                          '$chargerCount chargers',
                          '${layout.parkingPoints.length} robot bases',
                          '$zones operational zones',
                        ],
                      ),
                      _SummaryGroup(
                        title: 'Fleet',
                        rows: [
                          '${config.robotCount} robots',
                          '${config.initialCargoCount} initial cargo',
                          '1 cargo every ${config.cargoArrivalInterval} ticks',
                        ],
                      ),
                      _SummaryGroup(
                        title: 'Complexity',
                        rows: [_complexityLabel(layout)],
                      ),
                    ],
                  ),
                  _SelectionDetails(
                    selection: selection,
                    onDelete: onDeleteSelection,
                    onDuplicate: onDuplicateSelection,
                  ),
                  _ValidationDetails(
                    config: config,
                    layout: layout,
                    validation: validation,
                    showValidation: showValidation,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectionDetails extends StatelessWidget {
  const _SelectionDetails({
    required this.selection,
    required this.onDelete,
    required this.onDuplicate,
  });

  final _SelectionInfo? selection;
  final VoidCallback? onDelete;
  final VoidCallback? onDuplicate;

  @override
  Widget build(BuildContext context) {
    final info = selection;
    if (info == null) {
      return const _EmptyInspectorMessage(
        icon: Icons.ads_click_rounded,
        title: 'No selection',
        message: 'Choose Select, then click an object on the warehouse map.',
      );
    }
    return ListView(
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: info.color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(info.icon, color: info.color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    info.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: const Color(0xfff6fbfd),
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xff98a8b0),
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SummaryGroup(title: 'Properties', rows: info.rows),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: info.kind == _SelectionKind.empty
                    ? null
                    : onDuplicate,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Duplicate'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    info.kind == _SelectionKind.empty ? null : onDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ValidationDetails extends StatelessWidget {
  const _ValidationDetails({
    required this.config,
    required this.layout,
    required this.validation,
    required this.showValidation,
  });

  final ScenarioConfig config;
  final WarehouseLayout layout;
  final _ScenarioValidation validation;
  final bool showValidation;

  @override
  Widget build(BuildContext context) {
    final chargerCount = layout.stationsOfType(StationType.charging).length;
    final zones = layout.stations
        .where((station) => station.type != StationType.charging)
        .length;
    return ListView(
      children: [
        _ValidationChecklistRow(
          valid: layout.parkingPoints.isNotEmpty &&
              config.robotCount <= layout.parkingPoints.length,
          text: '${layout.parkingPoints.length} robot bases are usable',
        ),
        _ValidationChecklistRow(
          valid: zones >= 3,
          text: '$zones operational zones are placed',
        ),
        _ValidationChecklistRow(
          valid: chargerCount > 0,
          text: '$chargerCount chargers are reachable candidates',
        ),
        _ValidationChecklistRow(
          valid: !_hasObjectOverlaps(layout),
          text: 'No object overlaps detected',
        ),
        const SizedBox(height: 12),
        if (!showValidation && validation.hasErrors) const _ValidationHint(),
        ...validation.issues.map(_ValidationRow.new),
      ],
    );
  }
}

class _ValidationChecklistRow extends StatelessWidget {
  const _ValidationChecklistRow({
    required this.valid,
    required this.text,
  });

  final bool valid;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color =
        valid ? const Color(0xff35c57a) : const Color(0xffe7af45);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            valid ? Icons.check_circle_rounded : Icons.warning_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xffd8e0e4),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyInspectorMessage extends StatelessWidget {
  const _EmptyInspectorMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xff7f929b), size: 28),
            const SizedBox(height: 10),
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: const Color(0xfff6fbfd),
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xff95a5ad),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ValidationHint extends StatelessWidget {
  const _ValidationHint();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Run validation to review blocking issues before simulation.',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: const Color(0xff9ba8b0),
          ),
    );
  }
}

class _ValidationRow extends StatelessWidget {
  const _ValidationRow(this.issue);

  final _ValidationIssue issue;

  @override
  Widget build(BuildContext context) {
    final color = switch (issue.severity) {
      _ValidationSeverity.error => const Color(0xffe26464),
      _ValidationSeverity.warning => const Color(0xffe7af45),
      _ValidationSeverity.info => const Color(0xff35c57a),
    };
    final icon = switch (issue.severity) {
      _ValidationSeverity.error => Icons.error_rounded,
      _ValidationSeverity.warning => Icons.warning_rounded,
      _ValidationSeverity.info => Icons.check_circle_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              issue.description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xffd8e0e4),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryGroup extends StatelessWidget {
  const _SummaryGroup({required this.title, required this.rows});

  final String title;
  final List<String> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xff8f9da5),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                ),
          ),
          const SizedBox(height: 6),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                row,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xffdbe5ea),
                    ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
    this.initiallyExpanded = true,
  });

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      initiallyExpanded: initiallyExpanded,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
      ),
      children: children,
    );
  }
}

class _IntSetting extends StatelessWidget {
  const _IntSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.suffix = '',
    this.tooltip,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String suffix;
  final String? tooltip;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SettingField(
      label: label,
      value: value.toString(),
      suffix: suffix,
      tooltip: tooltip,
      onSubmitted: (raw) {
        final parsed = int.tryParse(raw.trim());
        if (parsed != null) {
          onChanged(parsed.clamp(min, max).toInt());
        }
      },
    );
  }
}

class _DoubleSetting extends StatelessWidget {
  const _DoubleSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.suffix = '',
    this.scale = 1,
    this.tooltip,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String suffix;
  final double scale;
  final String? tooltip;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SettingField(
      label: label,
      value: (value * scale).toStringAsFixed(scale == 1 ? 1 : 0),
      suffix: suffix,
      tooltip: tooltip,
      onSubmitted: (raw) {
        final parsed = double.tryParse(raw.trim());
        if (parsed != null) {
          onChanged((parsed / scale).clamp(min, max).toDouble());
        }
      },
    );
  }
}

class _SettingField extends StatelessWidget {
  const _SettingField({
    required this.label,
    required this.value,
    required this.onSubmitted,
    this.suffix = '',
    this.tooltip,
  });

  final String label;
  final String value;
  final String suffix;
  final String? tooltip;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(label)),
                if (tooltip != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: tooltip!,
                    child: const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Color(0xff8fa0a8),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            width: 96,
            child: TextFormField(
              key: ValueKey('$label-$value'),
              initialValue: value,
              textAlign: TextAlign.right,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                isDense: true,
                suffixText: suffix.isEmpty ? null : suffix,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
              ),
              onFieldSubmitted: onSubmitted,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorSnapshot {
  const _EditorSnapshot(this.config, this.layout);

  final ScenarioConfig config;
  final WarehouseLayout layout;
}

class _NewWarehouseResult {
  const _NewWarehouseResult({
    required this.name,
    required this.width,
    required this.height,
    required this.template,
  });

  final String name;
  final int width;
  final int height;
  final ManualTemplate template;
}

enum _SelectionKind { shelf, obstacle, station, robotBase, empty }

class _SelectionInfo {
  const _SelectionInfo({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.position,
    required this.rows,
    required this.icon,
    required this.color,
  });

  final _SelectionKind kind;
  final String title;
  final String subtitle;
  final GridPoint position;
  final List<String> rows;
  final IconData icon;
  final Color color;

  factory _SelectionInfo.fromLayout(WarehouseLayout layout, GridPoint point) {
    if (layout.shelves.contains(point)) {
      final slot = layout.shelfStorageSlots
          .where((slot) => slot.shelfPosition == point)
          .firstOrNull;
      return _SelectionInfo(
        kind: _SelectionKind.shelf,
        title: 'Selected Shelf',
        subtitle: 'Storage rack',
        position: point,
        icon: Icons.view_module_rounded,
        color: const Color(0xffffb14a),
        rows: [
          'Position ${_pointLabel(point)}',
          'Cargo slot ${slot == null ? 'Needs open side' : 'Enabled'}',
          if (slot != null) 'Access cell ${_pointLabel(slot.accessPoint)}',
          if (slot != null) 'Shelf ID ${slot.id}',
        ],
      );
    }
    if (layout.temporaryObstacles.contains(point)) {
      return _SelectionInfo(
        kind: _SelectionKind.obstacle,
        title: 'Selected Obstacle',
        subtitle: 'Blocked temporary cell',
        position: point,
        icon: Icons.block_rounded,
        color: const Color(0xffff5f46),
        rows: [
          'Position ${_pointLabel(point)}',
          'Blocks robot pathing',
        ],
      );
    }
    final station = layout.stationAt(point);
    if (station != null) {
      return _SelectionInfo(
        kind: _SelectionKind.station,
        title: _stationTitle(station.type),
        subtitle: station.id,
        position: point,
        icon: _stationIcon(station.type),
        color: _stationAccent(station.type),
        rows: [
          'Position ${_pointLabel(point)}',
          'Station ID ${station.id}',
          'Capacity ${station.capacity}',
          'Processing ${station.processingTicks} ticks',
        ],
      );
    }
    if (layout.parkingPoints.contains(point)) {
      return _SelectionInfo(
        kind: _SelectionKind.robotBase,
        title: 'Selected Robot Base',
        subtitle: 'Robot spawn and idle position',
        position: point,
        icon: Icons.precision_manufacturing_rounded,
        color: const Color(0xff9a6cff),
        rows: [
          'Position ${_pointLabel(point)}',
          'Used by robot startup placement',
        ],
      );
    }
    return _SelectionInfo(
      kind: _SelectionKind.empty,
      title: 'Empty Tile',
      subtitle: 'Available floor cell',
      position: point,
      icon: Icons.crop_square_rounded,
      color: const Color(0xff8fa0a8),
      rows: [
        'Position ${_pointLabel(point)}',
        'No object on this cell',
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (iterator.moveNext()) {
      return iterator.current;
    }
    return null;
  }
}

GridPoint? _nearestOpenCell(WarehouseLayout layout, GridPoint origin) {
  final visited = <GridPoint>{origin};
  final queue = <GridPoint>[origin];
  for (var index = 0; index < queue.length; index++) {
    final current = queue[index];
    for (final next in _neighbors(current, allowDiagonal: true)) {
      if (!layout.isInside(next) || !visited.add(next)) {
        continue;
      }
      if (!_isCellOccupied(layout, next)) {
        return next;
      }
      queue.add(next);
    }
  }
  return null;
}

bool _isCellOccupied(WarehouseLayout layout, GridPoint point) {
  return layout.shelves.contains(point) ||
      layout.temporaryObstacles.contains(point) ||
      layout.stationAt(point) != null ||
      layout.parkingPoints.contains(point);
}

bool _hasObjectOverlaps(WarehouseLayout layout) {
  final counts = <GridPoint, int>{};
  void add(GridPoint point) {
    counts.update(point, (value) => value + 1, ifAbsent: () => 1);
  }

  layout.shelves.forEach(add);
  layout.temporaryObstacles.forEach(add);
  for (final station in layout.stations) {
    add(station.position);
  }
  layout.parkingPoints.forEach(add);
  return counts.values.any((count) => count > 1);
}

String _stationTitle(StationType type) {
  return switch (type) {
    StationType.inbound => 'Selected Inbound Zone',
    StationType.storage => 'Selected Storage Zone',
    StationType.packing => 'Selected Packing Zone',
    StationType.outbound => 'Selected Outbound Zone',
    StationType.charging => 'Selected Charger',
    StationType.parking => 'Selected Parking Zone',
  };
}

IconData _stationIcon(StationType type) {
  return switch (type) {
    StationType.inbound => Icons.call_received_rounded,
    StationType.storage => Icons.warehouse_rounded,
    StationType.packing => Icons.inventory_2_rounded,
    StationType.outbound => Icons.call_made_rounded,
    StationType.charging => Icons.ev_station_rounded,
    StationType.parking => Icons.local_parking_rounded,
  };
}

Color _stationAccent(StationType type) {
  return switch (type) {
    StationType.inbound => const Color(0xff4aa0ff),
    StationType.storage => const Color(0xff9a6cff),
    StationType.packing => const Color(0xffff8a1c),
    StationType.outbound => const Color(0xff2fdb8f),
    StationType.charging => const Color(0xff20c7bc),
    StationType.parking => const Color(0xff8fa0a8),
  };
}

enum _ValidationSeverity { error, warning, info }

class _ValidationIssue {
  const _ValidationIssue({
    required this.severity,
    required this.description,
  });

  final _ValidationSeverity severity;
  final String description;
}

class _ScenarioValidation {
  const _ScenarioValidation(this.issues);

  final List<_ValidationIssue> issues;

  List<_ValidationIssue> get errors {
    return issues
        .where((issue) => issue.severity == _ValidationSeverity.error)
        .toList();
  }

  List<_ValidationIssue> get warnings {
    return issues
        .where((issue) => issue.severity == _ValidationSeverity.warning)
        .toList();
  }

  bool get hasErrors => errors.isNotEmpty;
}

_ScenarioValidation _validateScenario(
  ScenarioConfig config,
  WarehouseLayout layout,
) {
  final issues = <_ValidationIssue>[];
  void error(String description) {
    issues.add(
      _ValidationIssue(
        severity: _ValidationSeverity.error,
        description: description,
      ),
    );
  }

  void warning(String description) {
    issues.add(
      _ValidationIssue(
        severity: _ValidationSeverity.warning,
        description: description,
      ),
    );
  }

  if (layout.width < 8 || layout.height < 8) {
    error('Warehouse dimensions must be at least 8 x 8 cells.');
  }
  if (layout.stationsOfType(StationType.inbound).isEmpty) {
    error('Add one inbound zone.');
  }
  if (layout.stationsOfType(StationType.packing).isEmpty) {
    error('Add one packing zone.');
  }
  if (layout.stationsOfType(StationType.outbound).isEmpty) {
    error('Add one outbound zone.');
  }
  if (layout.stationsOfType(StationType.charging).isEmpty) {
    error('Add at least one charger.');
  }
  if (layout.parkingPoints.isEmpty) {
    error('Add at least one robot base.');
  }
  if (config.robotCount > layout.parkingPoints.length) {
    error(
      'Robot count is greater than usable robot bases. Add bases or lower robot count.',
    );
  }
  if (layout.shelfStorageSlots.isEmpty) {
    error('Add at least one shelf with an open adjacent access cell.');
  }

  final occupied = <GridPoint, String>{};
  for (final point in layout.shelves) {
    occupied[point] = 'shelf';
  }
  for (final point in layout.temporaryObstacles) {
    if (occupied.containsKey(point)) {
      error('Obstacle overlaps ${occupied[point]} at ${_pointLabel(point)}.');
    }
    occupied[point] = 'obstacle';
  }
  for (final station in layout.stations) {
    if (occupied.containsKey(station.position)) {
      error(
        '${station.type.name} overlaps ${occupied[station.position]} at ${_pointLabel(station.position)}.',
      );
    }
    occupied[station.position] = station.type.name;
  }
  for (final point in layout.parkingPoints) {
    if (occupied.containsKey(point)) {
      error('Robot base overlaps ${occupied[point]} at ${_pointLabel(point)}.');
    }
  }

  for (final base in layout.parkingPoints) {
    if (!_hasOpenExit(layout, base)) {
      error('Robot base at ${_pointLabel(base)} has no open exit.');
    }
  }

  if (layout.parkingPoints.isNotEmpty) {
    final start = layout.parkingPoints.first;
    for (final station in layout.stations) {
      if (!_isReachable(layout, start, station.position, config.diagonalMovement)) {
        error('${station.type.name} at ${_pointLabel(station.position)} is unreachable.');
      }
    }
  }

  final chargerCount = layout.stationsOfType(StationType.charging).length;
  if (chargerCount > 0 && config.robotCount / chargerCount > 4) {
    warning('Low charger ratio may create charging queues.');
  }
  if (config.robotCount == layout.parkingPoints.length &&
      layout.parkingPoints.isNotEmpty) {
    warning('No spare robot bases are available.');
  }
  final blockedPct =
      (layout.shelves.length + layout.temporaryObstacles.length) /
          math.max(1, layout.width * layout.height);
  if (blockedPct > 0.45) {
    warning('Very high blocked-cell density may create congestion.');
  }
  if (config.urgentCargoProbability > 0.55) {
    warning('Urgent cargo probability is unusually high.');
  }
  if (config.simulationDuration < 120) {
    warning('Simulation duration is very short for comparison runs.');
  }

  if (issues.isEmpty) {
    issues.add(
      const _ValidationIssue(
        severity: _ValidationSeverity.info,
        description: 'Scenario is valid and ready to run.',
      ),
    );
  }
  return _ScenarioValidation(issues);
}

bool _hasOpenExit(WarehouseLayout layout, GridPoint point) {
  return _neighbors(point, allowDiagonal: false).any((neighbor) {
    return layout.isInside(neighbor) &&
        !layout.shelves.contains(neighbor) &&
        !layout.temporaryObstacles.contains(neighbor);
  });
}

bool _isReachable(
  WarehouseLayout layout,
  GridPoint start,
  GridPoint goal,
  bool allowDiagonal,
) {
  if (start == goal) {
    return true;
  }
  final visited = <GridPoint>{start};
  final queue = <GridPoint>[start];
  for (var index = 0; index < queue.length; index++) {
    final current = queue[index];
    for (final next in _neighbors(current, allowDiagonal: allowDiagonal)) {
      if (!layout.isInside(next) ||
          visited.contains(next) ||
          layout.shelves.contains(next) ||
          layout.temporaryObstacles.contains(next)) {
        continue;
      }
      if (next == goal) {
        return true;
      }
      visited.add(next);
      queue.add(next);
    }
  }
  return false;
}

Iterable<GridPoint> _neighbors(
  GridPoint point, {
  required bool allowDiagonal,
}) sync* {
  const cardinal = [
    GridPoint(0, -1),
    GridPoint(1, 0),
    GridPoint(0, 1),
    GridPoint(-1, 0),
  ];
  for (final offset in cardinal) {
    yield GridPoint(point.x + offset.x, point.y + offset.y);
  }
  if (!allowDiagonal) {
    return;
  }
  const diagonal = [
    GridPoint(-1, -1),
    GridPoint(1, -1),
    GridPoint(1, 1),
    GridPoint(-1, 1),
  ];
  for (final offset in diagonal) {
    yield GridPoint(point.x + offset.x, point.y + offset.y);
  }
}

WarehouseLayout _clipLayoutToSize(
  WarehouseLayout layout,
  int width,
  int height,
) {
  bool inside(GridPoint point) {
    return point.x >= 0 && point.y >= 0 && point.x < width && point.y < height;
  }

  return layout.copyWith(
    width: width,
    height: height,
    shelves: layout.shelves.where(inside).toSet(),
    temporaryObstacles: layout.temporaryObstacles.where(inside).toSet(),
    stations: layout.stations.where((station) => inside(station.position)).toList(),
    parkingPoints: layout.parkingPoints.where(inside).toList(),
    shelfStorageSlots: layout.shelfStorageSlots
        .where((slot) => inside(slot.shelfPosition) && inside(slot.accessPoint))
        .toList(),
  );
}

int _countRemovedByResize(WarehouseLayout layout, int width, int height) {
  bool outside(GridPoint point) {
    return point.x < 0 || point.y < 0 || point.x >= width || point.y >= height;
  }

  return layout.shelves.where(outside).length +
      layout.temporaryObstacles.where(outside).length +
      layout.stations.where((station) => outside(station.position)).length +
      layout.parkingPoints.where(outside).length;
}

String _complexityLabel(WarehouseLayout layout) {
  final blocked =
      layout.shelves.length + layout.temporaryObstacles.length + layout.stations.length;
  final pct = blocked / math.max(1, layout.width * layout.height);
  if (pct < 0.12) {
    return 'Low complexity';
  }
  if (pct < 0.26) {
    return 'Medium complexity';
  }
  return 'High complexity';
}

String _pointLabel(GridPoint point) => '(${point.x}, ${point.y})';
