import 'dart:math';

import 'package:flutter/material.dart';

import 'scenario_models.dart';

class WarehouseMapEditor extends StatefulWidget {
  const WarehouseMapEditor({
    required this.layout,
    required this.onChanged,
    this.showGrid = true,
    this.height,
    this.selectedPoint,
    this.onSelectionChanged,
    super.key,
  });

  final WarehouseLayout layout;
  final ValueChanged<WarehouseLayout> onChanged;
  final bool showGrid;
  final double? height;
  final GridPoint? selectedPoint;
  final ValueChanged<GridPoint?>? onSelectionChanged;

  @override
  State<WarehouseMapEditor> createState() => _WarehouseMapEditorState();
}

class _WarehouseMapEditorState extends State<WarehouseMapEditor> {
  late WarehouseLayout _draft;
  _MapEditorTool _tool = _MapEditorTool.select;

  @override
  void initState() {
    super.initState();
    _draft = _withPreviewShelfSlots(widget.layout);
  }

  @override
  void didUpdateWidget(covariant WarehouseMapEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout != widget.layout) {
      _draft = _withPreviewShelfSlots(widget.layout);
    }
  }

  @override
  Widget build(BuildContext context) {
    final validation = _validateDraft(_draft);
    final canvas = _EditorCanvasFrame(
      height: widget.height,
      child: _EditorCanvas(
        layout: _draft,
        tool: _tool,
        showGrid: widget.showGrid,
        selectedPoint: widget.selectedPoint,
        onPaintCell: _paintCell,
        onEraseCell: _clearCell,
        onSelectCell: _selectCell,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CountPill(
                    icon: Icons.view_module_rounded,
                    label: 'Shelves',
                    value: _draft.shelves.length.toString(),
                    color: const Color(0xffffb14a),
                  ),
                  _CountPill(
                    icon: Icons.inventory_2_rounded,
                    label: 'Slots',
                    value: _draft.shelfStorageSlots.length.toString(),
                    color: const Color(0xff0ad0a6),
                  ),
                  _CountPill(
                    icon: Icons.precision_manufacturing_rounded,
                    label: 'Bases',
                    value: _draft.parkingPoints.length.toString(),
                    color: const Color(0xff4aa0ff),
                  ),
                  _CountPill(
                    icon: Icons.ev_station_rounded,
                    label: 'Chargers',
                    value: _stationsOf(StationType.charging).length.toString(),
                    color: const Color(0xff20c7bc),
                  ),
                  _CountPill(
                    icon: Icons.block_rounded,
                    label: 'Obstacles',
                    value: _draft.temporaryObstacles.length.toString(),
                    color: const Color(0xffff5f46),
                  ),
                  _CountPill(
                    icon: Icons.hub_rounded,
                    label: 'Zones',
                    value: _operationalZones.length.toString(),
                    color: const Color(0xff8fb0ff),
                  ),
                ],
              ),
            ),
            Text(
              'Live draft',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: const Color(0xff9fb0b8),
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tool in _MapEditorTool.values)
              _ToolButton(
                tool: tool,
                selected: tool == _tool,
                onPressed: () {
                  setState(() {
                    _tool = tool;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        canvas,
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: validation.canApply
              ? Text(
                  'Current map is valid.',
                  key: const ValueKey('valid'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xff9fb0b8),
                      ),
                )
              : Text(
                  validation.problems.join('  |  '),
                  key: const ValueKey('invalid'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xffffb14a),
                        fontWeight: FontWeight.w700,
                      ),
                ),
        ),
      ],
    );
  }

  void _selectCell(GridPoint point) {
    if (!_draft.isInside(point)) {
      widget.onSelectionChanged?.call(null);
      return;
    }
    widget.onSelectionChanged?.call(point);
  }

  void _clearCell(GridPoint point) {
    _paintCell(point, overrideTool: _MapEditorTool.erase);
  }

  void _paintCell(GridPoint point, {_MapEditorTool? overrideTool}) {
    if (!_draft.isInside(point)) {
      return;
    }
    final activeTool = overrideTool ?? _tool;
    if (activeTool == _MapEditorTool.select) {
      _selectCell(point);
      return;
    }

    final shelves = {..._draft.shelves};
    final temporaryObstacles = {..._draft.temporaryObstacles};
    var stations = [..._draft.stations];
    final parkingPoints = [..._draft.parkingPoints];

    void clearCell() {
      shelves.remove(point);
      temporaryObstacles.remove(point);
      stations = stations.where((station) => station.position != point).toList();
      parkingPoints.removeWhere((parking) => parking == point);
    }

    switch (activeTool) {
      case _MapEditorTool.select:
        break;
      case _MapEditorTool.erase:
        clearCell();
        break;
      case _MapEditorTool.shelf:
        clearCell();
        shelves.add(point);
        break;
      case _MapEditorTool.obstacle:
        clearCell();
        temporaryObstacles.add(point);
        break;
      case _MapEditorTool.inbound:
      case _MapEditorTool.packing:
      case _MapEditorTool.outbound:
      case _MapEditorTool.charger:
        clearCell();
        final station = _stationForTool(activeTool, point);
        if (_singleStationType(station.type)) {
          stations =
              stations.where((item) => item.type != station.type).toList();
        }
        stations.add(station);
        break;
      case _MapEditorTool.robotBase:
        clearCell();
        if (!parkingPoints.contains(point)) {
          parkingPoints.add(point);
        }
        break;
    }

    final nextLayout = _withPreviewShelfSlots(
      _draft.copyWith(
        shelves: shelves,
        temporaryObstacles: temporaryObstacles,
        stations: _renumberStations(stations),
        parkingPoints: parkingPoints,
      ),
    );

    setState(() {
      _draft = nextLayout;
    });
    widget.onSelectionChanged?.call(point);
    widget.onChanged(nextLayout);
  }

  List<WarehouseStation> _stationsOf(StationType type) {
    return _draft.stations.where((station) => station.type == type).toList();
  }

  List<WarehouseStation> get _operationalZones {
    return _draft.stations
        .where((station) => station.type != StationType.charging)
        .toList();
  }
}

class _EditorCanvasFrame extends StatelessWidget {
  const _EditorCanvasFrame({
    required this.child,
    this.height,
  });

  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final frame = DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff0d1519),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: child,
      ),
    );

    if (height != null) {
      return SizedBox(height: height, child: frame);
    }
    return Expanded(child: frame);
  }
}

class _EditorCanvas extends StatefulWidget {
  const _EditorCanvas({
    required this.layout,
    required this.tool,
    required this.showGrid,
    required this.onPaintCell,
    required this.onEraseCell,
    required this.onSelectCell,
    this.selectedPoint,
  });

  final WarehouseLayout layout;
  final _MapEditorTool tool;
  final bool showGrid;
  final ValueChanged<GridPoint> onPaintCell;
  final ValueChanged<GridPoint> onEraseCell;
  final ValueChanged<GridPoint> onSelectCell;
  final GridPoint? selectedPoint;

  @override
  State<_EditorCanvas> createState() => _EditorCanvasState();
}

class _EditorCanvasState extends State<_EditorCanvas> {
  final TransformationController _transformationController =
      TransformationController();
  GridPoint? _lastPaintedPoint;
  GridPoint? _hoveredPoint;
  Size? _lastContentSize;
  bool _userMovedViewport = false;
  bool _panMode = false;
  int _zoomPercent = 100;

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_syncZoomPercent);
  }

  @override
  void didUpdateWidget(covariant _EditorCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout.width != widget.layout.width ||
        oldWidget.layout.height != widget.layout.height) {
      _userMovedViewport = false;
    }
  }

  @override
  void dispose() {
    _transformationController.removeListener(_syncZoomPercent);
    _transformationController.dispose();
    super.dispose();
  }

  void _syncZoomPercent() {
    final next = (_transformationController.value.getMaxScaleOnAxis() * 100)
        .round()
        .clamp(1, 400);
    if (next == _zoomPercent || !mounted) {
      return;
    }
    setState(() => _zoomPercent = next);
  }

  void _zoom(double factor) {
    _userMovedViewport = true;
    _transformationController.value =
        Matrix4.copy(_transformationController.value)..scale(factor);
  }

  void _fitToView(BoxConstraints constraints, Size contentSize) {
    final viewportWidth = max(1.0, constraints.maxWidth);
    final viewportHeight = max(1.0, constraints.maxHeight);
    final scale = min(
      viewportWidth / contentSize.width,
      viewportHeight / contentSize.height,
    ).clamp(0.28, 4.0).toDouble();
    final dx = (viewportWidth - contentSize.width * scale) / 2;
    final dy = (viewportHeight - contentSize.height * scale) / 2;
    _transformationController.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(scale);
  }

  void _fitToContent(BoxConstraints constraints, Size contentSize) {
    final bounds = _contentBounds();
    if (bounds == null) {
      _fitToView(constraints, contentSize);
      return;
    }
    _fitToRect(constraints, bounds.inflate(84), contentSize);
  }

  void _centerSelection(BoxConstraints constraints, Size contentSize) {
    final selected = widget.selectedPoint;
    if (selected == null) {
      _fitToContent(constraints, contentSize);
      return;
    }
    _fitToRect(
      constraints,
      Rect.fromLTWH(selected.x * 28.0, selected.y * 28.0, 28.0, 28.0)
          .inflate(112),
      contentSize,
    );
  }

  void _fitToRect(
    BoxConstraints constraints,
    Rect rawRect,
    Size contentSize,
  ) {
    final viewportWidth = max(1.0, constraints.maxWidth);
    final viewportHeight = max(1.0, constraints.maxHeight);
    final rect = rawRect.intersect(Offset.zero & contentSize);
    final scale = min(
      viewportWidth / max(1, rect.width),
      viewportHeight / max(1, rect.height),
    ).clamp(0.28, 4.0).toDouble();
    final dx = viewportWidth / 2 - rect.center.dx * scale;
    final dy = viewportHeight / 2 - rect.center.dy * scale;
    _userMovedViewport = true;
    _transformationController.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(scale);
  }

  Rect? _contentBounds() {
    final points = <GridPoint>[
      ...widget.layout.shelves,
      ...widget.layout.temporaryObstacles,
      ...widget.layout.stations.map((station) => station.position),
      ...widget.layout.parkingPoints,
    ];
    if (points.isEmpty) {
      return null;
    }
    var minX = points.first.x;
    var minY = points.first.y;
    var maxX = points.first.x;
    var maxY = points.first.y;
    for (final point in points.skip(1)) {
      minX = min(minX, point.x);
      minY = min(minY, point.y);
      maxX = max(maxX, point.x);
      maxY = max(maxY, point.y);
    }
    const cellSize = 28.0;
    return Rect.fromLTRB(
      minX * cellSize,
      minY * cellSize,
      (maxX + 1) * cellSize,
      (maxY + 1) * cellSize,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const cellSize = 28.0;
        final size = Size(
          widget.layout.width * cellSize,
          widget.layout.height * cellSize,
        );
        if (_lastContentSize != size) {
          _lastContentSize = size;
          _userMovedViewport = false;
        }
        if (!_userMovedViewport) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _fitToView(constraints, size);
            }
          });
        }

        GridPoint pointFromLocal(Offset local) {
          return GridPoint(
            (local.dx / cellSize).floor(),
            (local.dy / cellSize).floor(),
          );
        }

        void updateHover(Offset localPosition) {
          final point = pointFromLocal(localPosition);
          if (_hoveredPoint == point) {
            return;
          }
          setState(() {
            _hoveredPoint = widget.layout.isInside(point) ? point : null;
          });
        }

        return Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: InteractiveViewer(
                transformationController: _transformationController,
                constrained: false,
                minScale: 0.28,
                maxScale: 4,
                boundaryMargin: const EdgeInsets.all(420),
                onInteractionStart: (_) {
                  _userMovedViewport = true;
                },
                child: MouseRegion(
                  cursor: _panMode
                      ? SystemMouseCursors.grab
                      : SystemMouseCursors.precise,
                  onHover: (event) => updateHover(event.localPosition),
                  onExit: (_) => setState(() => _hoveredPoint = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: _panMode
                        ? null
                        : (details) {
                            _lastPaintedPoint = null;
                            final point = pointFromLocal(details.localPosition);
                            if (widget.tool == _MapEditorTool.select) {
                              widget.onSelectCell(point);
                            } else {
                              widget.onPaintCell(point);
                            }
                          },
                    onSecondaryTapDown: _panMode
                        ? null
                        : (details) {
                            _lastPaintedPoint = null;
                            widget.onEraseCell(
                              pointFromLocal(details.localPosition),
                            );
                          },
                    onPanStart: _panMode
                        ? null
                        : (_) {
                            _lastPaintedPoint = null;
                          },
                    onPanUpdate: _panMode
                        ? null
                        : (details) {
                            final point =
                                pointFromLocal(details.localPosition);
                            if (widget.tool == _MapEditorTool.select) {
                              return;
                            }
                            if (_lastPaintedPoint == point) {
                              return;
                            }
                            _lastPaintedPoint = point;
                            widget.onPaintCell(point);
                          },
                    child: CustomPaint(
                      size: size,
                      painter: _EditorPainter(
                        layout: widget.layout,
                        tool: widget.tool,
                        showGrid: widget.showGrid,
                        cellSize: cellSize,
                        previewPoint: _hoveredPoint,
                        selectedPoint: widget.selectedPoint,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: _EditorViewportControls(
                panMode: _panMode,
                zoomPercent: _zoomPercent,
                hasSelection: widget.selectedPoint != null,
                onZoomIn: () => _zoom(1.18),
                onZoomOut: () => _zoom(0.84),
                onFit: () {
                  _userMovedViewport = false;
                  _fitToView(constraints, size);
                },
                onFitContent: () => _fitToContent(constraints, size),
                onCenterSelection: () => _centerSelection(constraints, size),
                onTogglePanMode: () {
                  setState(() => _panMode = !_panMode);
                },
              ),
            ),
            Positioned(
              left: 12,
              right: 220,
              bottom: 12,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: _EditorStatusStrip(
                    tool: widget.tool,
                    point: _hoveredPoint,
                    zoomPercent: _zoomPercent,
                    panMode: _panMode,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EditorViewportControls extends StatelessWidget {
  const _EditorViewportControls({
    required this.panMode,
    required this.zoomPercent,
    required this.hasSelection,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFit,
    required this.onFitContent,
    required this.onCenterSelection,
    required this.onTogglePanMode,
  });

  final bool panMode;
  final int zoomPercent;
  final bool hasSelection;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFit;
  final VoidCallback onFitContent;
  final VoidCallback onCenterSelection;
  final VoidCallback onTogglePanMode;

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
              _EditorViewportButton(
                tooltip: 'Zoom out',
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
              _EditorViewportButton(
                tooltip: 'Zoom in',
                icon: Icons.add_rounded,
                onPressed: onZoomIn,
              ),
            ],
          ),
          Container(
            width: 188,
            height: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _EditorViewportButton(
                tooltip: 'Fit warehouse',
                icon: Icons.fit_screen_rounded,
                onPressed: onFit,
              ),
              _EditorViewportButton(
                tooltip: 'Fit content',
                icon: Icons.filter_center_focus_rounded,
                onPressed: onFitContent,
              ),
              _EditorViewportButton(
                tooltip: 'Centre selection',
                icon: Icons.center_focus_strong_rounded,
                onPressed: hasSelection ? onCenterSelection : null,
              ),
              _EditorViewportButton(
                tooltip:
                    panMode ? 'Switch to edit mode' : 'Switch to pan mode',
                icon: panMode
                    ? Icons.edit_location_alt_rounded
                    : Icons.pan_tool_alt_rounded,
                selected: panMode,
                onPressed: onTogglePanMode,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditorViewportButton extends StatelessWidget {
  const _EditorViewportButton({
    required this.tooltip,
    required this.icon,
    this.onPressed,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          fixedSize: const Size(34, 34),
          minimumSize: const Size(34, 34),
          padding: EdgeInsets.zero,
          foregroundColor:
              onPressed == null
                  ? const Color(0xff667780)
                  : selected
                      ? const Color(0xff12d6b1)
                      : const Color(0xffc5d0d6),
          backgroundColor:
              selected ? const Color(0xff14352f) : Colors.transparent,
          hoverColor: const Color(0xff1d2a31),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }
}

class _EditorStatusStrip extends StatelessWidget {
  const _EditorStatusStrip({
    required this.tool,
    required this.point,
    required this.zoomPercent,
    required this.panMode,
  });

  final _MapEditorTool tool;
  final GridPoint? point;
  final int zoomPercent;
  final bool panMode;

  @override
  Widget build(BuildContext context) {
    final cellText = point == null ? 'Cell: none' : 'Cell: ${point!.x}, ${point!.y}';
    final modeText = panMode
        ? 'Pan mode active'
        : tool == _MapEditorTool.select
            ? 'Select tool active - click an object to inspect - right-click to erase'
            : '${tool.label} tool active - click or drag to apply - right-click to erase';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff10191e).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Text(
          '$cellText   |   $modeText   |   Zoom: $zoomPercent%',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: const Color(0xffd7e1e6),
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

class _EditorPainter extends CustomPainter {
  const _EditorPainter({
    required this.layout,
    required this.tool,
    required this.showGrid,
    required this.cellSize,
    this.previewPoint,
    this.selectedPoint,
  });

  final WarehouseLayout layout;
  final _MapEditorTool tool;
  final bool showGrid;
  final double cellSize;
  final GridPoint? previewPoint;
  final GridPoint? selectedPoint;

  @override
  void paint(Canvas canvas, Size size) {
    _drawFloor(canvas);
    _drawShelfAccess(canvas);
    _drawShelves(canvas);
    _drawObstacles(canvas);
    _drawStations(canvas);
    _drawParking(canvas);
    _drawPreview(canvas);
    _drawSelection(canvas);
    if (showGrid) {
      _drawGrid(canvas, size);
    }
  }

  void _drawFloor(Canvas canvas) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var y = 0; y < layout.height; y++) {
      for (var x = 0; x < layout.width; x++) {
        paint.color = (x + y) % 2 == 0
            ? const Color(0xff172126)
            : const Color(0xff141d22);
        canvas.drawRect(_rect(GridPoint(x, y)).deflate(0.5), paint);
      }
    }
  }

  void _drawShelfAccess(Canvas canvas) {
    final paint = Paint()
      ..color = const Color(0xff0ad0a6).withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    for (final slot in layout.shelfStorageSlots) {
      canvas.drawCircle(_center(slot.accessPoint), cellSize * 0.12, paint);
      canvas.drawLine(
        _center(slot.accessPoint),
        _center(slot.shelfPosition),
        Paint()
          ..color = const Color(0xff0ad0a6).withValues(alpha: 0.18)
          ..strokeWidth = 2,
      );
    }
  }

  void _drawShelves(Canvas canvas) {
    final paint = Paint()..color = const Color(0xff9a6a37);
    final railPaint = Paint()..color = const Color(0xffffb14a);
    for (final point in layout.shelves) {
      final rect = _rect(point).deflate(cellSize * 0.12);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.08)),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          rect.left + cellSize * 0.12,
          rect.top + cellSize * 0.16,
          rect.width - cellSize * 0.24,
          max(2, cellSize * 0.08),
        ),
        railPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          rect.left + cellSize * 0.12,
          rect.bottom - cellSize * 0.24,
          rect.width - cellSize * 0.24,
          max(2, cellSize * 0.08),
        ),
        railPaint,
      );
    }
  }

  void _drawObstacles(Canvas canvas) {
    final fill = Paint()..color = const Color(0xffc7523d);
    final stroke = Paint()
      ..color = const Color(0xff10181d)
      ..strokeWidth = max(2, cellSize * 0.08)
      ..strokeCap = StrokeCap.round;
    for (final point in layout.temporaryObstacles) {
      final rect = _rect(point).deflate(cellSize * 0.2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.1)),
        fill,
      );
      canvas.drawLine(rect.topLeft, rect.bottomRight, stroke);
      canvas.drawLine(rect.topRight, rect.bottomLeft, stroke);
    }
  }

  void _drawStations(Canvas canvas) {
    for (final station in layout.stations) {
      final rect = _rect(station.position).deflate(cellSize * 0.12);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.12)),
        Paint()..color = _stationColor(station.type),
      );
      _drawLabel(canvas, _stationLabel(station.type), rect.center);
    }
  }

  void _drawParking(Canvas canvas) {
    for (final point in layout.parkingPoints) {
      final rect = _rect(point).deflate(cellSize * 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.1)),
        Paint()
          ..color = const Color(0xff4aa0ff).withValues(alpha: 0.14)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.1)),
        Paint()
          ..color = const Color(0xff4aa0ff)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, 'B', rect.center);
    }
  }

  void _drawGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    for (var x = 0; x <= layout.width; x++) {
      final dx = x * cellSize;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
    }
    for (var y = 0; y <= layout.height; y++) {
      final dy = y * cellSize;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
  }

  void _drawPreview(Canvas canvas) {
    final point = previewPoint;
    if (point == null || !layout.isInside(point)) {
      return;
    }
    final rect = _rect(point).deflate(cellSize * 0.08);
    final valid = tool == _MapEditorTool.select ||
        tool == _MapEditorTool.erase ||
        !_cellHasObject(point);
    final color = valid ? tool.color : const Color(0xffe26464);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.10)),
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.10)),
      Paint()
        ..color = color.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _drawSelection(Canvas canvas) {
    final point = selectedPoint;
    if (point == null || !layout.isInside(point)) {
      return;
    }
    final rect = _rect(point).deflate(cellSize * 0.06);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.12)),
      Paint()
        ..color = const Color(0xfff6fbfd)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(2), Radius.circular(cellSize * 0.08)),
      Paint()
        ..color = const Color(0xff12d6b1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  bool _cellHasObject(GridPoint point) {
    return layout.shelves.contains(point) ||
        layout.temporaryObstacles.contains(point) ||
        layout.stationAt(point) != null ||
        layout.parkingPoints.contains(point);
  }

  void _drawLabel(Canvas canvas, String label, Offset center) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: const Color(0xfff6fbfd),
          fontSize: max(8, cellSize * 0.28),
          fontWeight: FontWeight.w900,
          shadows: const [
            Shadow(
              color: Color(0xdd05090c),
              blurRadius: 3,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  Rect _rect(GridPoint point) {
    return Rect.fromLTWH(
      point.x * cellSize,
      point.y * cellSize,
      cellSize,
      cellSize,
    );
  }

  Offset _center(GridPoint point) {
    return Offset(
      point.x * cellSize + cellSize / 2,
      point.y * cellSize + cellSize / 2,
    );
  }

  @override
  bool shouldRepaint(_EditorPainter oldDelegate) {
    return oldDelegate.layout != layout ||
        oldDelegate.tool != tool ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.cellSize != cellSize ||
        oldDelegate.previewPoint != previewPoint ||
        oldDelegate.selectedPoint != selectedPoint;
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.selected,
    required this.onPressed,
  });

  final _MapEditorTool tool;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tool.tooltip,
      child: Material(
        color: selected
            ? tool.color.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? tool.color.withValues(alpha: 0.72)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(tool.icon, size: 18, color: tool.color),
                const SizedBox(width: 7),
                Text(
                  tool.label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: selected
                            ? const Color(0xfff6fbfd)
                            : const Color(0xffc3cdd3),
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

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Text(
            '$label $value',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xffd5dde2),
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

enum _MapEditorTool {
  select,
  erase,
  shelf,
  obstacle,
  inbound,
  packing,
  outbound,
  charger,
  robotBase,
}

extension _MapEditorToolDetails on _MapEditorTool {
  String get label {
    return switch (this) {
      _MapEditorTool.select => 'Select',
      _MapEditorTool.erase => 'Erase',
      _MapEditorTool.shelf => 'Shelf',
      _MapEditorTool.obstacle => 'Obstacle',
      _MapEditorTool.inbound => 'Inbound',
      _MapEditorTool.packing => 'Packing',
      _MapEditorTool.outbound => 'Outbound',
      _MapEditorTool.charger => 'Charger',
      _MapEditorTool.robotBase => 'Base',
    };
  }

  String get tooltip {
    return switch (this) {
      _MapEditorTool.select => 'Select and inspect a tile',
      _MapEditorTool.erase => 'Clear a tile',
      _MapEditorTool.shelf => 'Place a storage shelf',
      _MapEditorTool.obstacle => 'Place a temporary obstacle',
      _MapEditorTool.inbound => 'Place the inbound dock',
      _MapEditorTool.packing => 'Place the packing station',
      _MapEditorTool.outbound => 'Place the outbound dock',
      _MapEditorTool.charger => 'Place a charger',
      _MapEditorTool.robotBase => 'Place a robot start base',
    };
  }

  IconData get icon {
    return switch (this) {
      _MapEditorTool.select => Icons.ads_click_rounded,
      _MapEditorTool.erase => Icons.cleaning_services_rounded,
      _MapEditorTool.shelf => Icons.view_module_rounded,
      _MapEditorTool.obstacle => Icons.block_rounded,
      _MapEditorTool.inbound => Icons.call_received_rounded,
      _MapEditorTool.packing => Icons.inventory_2_rounded,
      _MapEditorTool.outbound => Icons.call_made_rounded,
      _MapEditorTool.charger => Icons.ev_station_rounded,
      _MapEditorTool.robotBase => Icons.precision_manufacturing_rounded,
    };
  }

  Color get color {
    return switch (this) {
      _MapEditorTool.select => const Color(0xff8fb0ff),
      _MapEditorTool.erase => const Color(0xffc3cdd3),
      _MapEditorTool.shelf => const Color(0xffffb14a),
      _MapEditorTool.obstacle => const Color(0xffff5f46),
      _MapEditorTool.inbound => const Color(0xff4aa0ff),
      _MapEditorTool.packing => const Color(0xffff8a1c),
      _MapEditorTool.outbound => const Color(0xff2fdb8f),
      _MapEditorTool.charger => const Color(0xff20c7bc),
      _MapEditorTool.robotBase => const Color(0xff9a6cff),
    };
  }
}

WarehouseStation _stationForTool(_MapEditorTool tool, GridPoint point) {
  final type = switch (tool) {
    _MapEditorTool.inbound => StationType.inbound,
    _MapEditorTool.packing => StationType.packing,
    _MapEditorTool.outbound => StationType.outbound,
    _MapEditorTool.charger => StationType.charging,
    _ => StationType.parking,
  };
  return WarehouseStation(
    id: '${_stationPrefix(type)}-draft',
    type: type,
    position: point,
    capacity: switch (type) {
      StationType.inbound => 4,
      StationType.packing => 3,
      StationType.outbound => 5,
      StationType.charging => 1,
      StationType.storage || StationType.parking => 1,
    },
    processingTicks: switch (type) {
      StationType.inbound => 3,
      StationType.packing => 6,
      StationType.outbound => 2,
      StationType.charging || StationType.storage || StationType.parking => 0,
    },
  );
}

bool _singleStationType(StationType type) {
  return type == StationType.inbound ||
      type == StationType.packing ||
      type == StationType.outbound;
}

List<WarehouseStation> _renumberStations(List<WarehouseStation> stations) {
  final counters = <StationType, int>{};
  return [
    for (final station in stations) _renumberStation(station, counters),
  ];
}

WarehouseStation _renumberStation(
  WarehouseStation station,
  Map<StationType, int> counters,
) {
  final next = counters.update(
    station.type,
    (value) => value + 1,
    ifAbsent: () => 1,
  );
  return station.copyWithId('${_stationPrefix(station.type)}-$next');
}

String _stationPrefix(StationType type) {
  return switch (type) {
    StationType.inbound => 'inbound',
    StationType.storage => 'storage',
    StationType.packing => 'packing',
    StationType.outbound => 'outbound',
    StationType.charging => 'charger',
    StationType.parking => 'parking',
  };
}

Color _stationColor(StationType type) {
  return switch (type) {
    StationType.inbound => const Color(0xff3876c8),
    StationType.storage => const Color(0xff7a5cc8),
    StationType.packing => const Color(0xffd0792d),
    StationType.outbound => const Color(0xff2f9e71),
    StationType.charging => const Color(0xff2297a6),
    StationType.parking => const Color(0xff69717c),
  };
}

String _stationLabel(StationType type) {
  return switch (type) {
    StationType.inbound => 'IN',
    StationType.storage => 'STO',
    StationType.packing => 'PKG',
    StationType.outbound => 'OUT',
    StationType.charging => 'CH',
    StationType.parking => 'P',
  };
}

WarehouseLayout _withPreviewShelfSlots(WarehouseLayout layout) {
  return layout.copyWith(shelfStorageSlots: _previewShelfSlots(layout));
}

WarehouseLayout withPreviewShelfStorageSlots(WarehouseLayout layout) {
  return _withPreviewShelfSlots(layout);
}

List<ShelfStorageSlot> _previewShelfSlots(WarehouseLayout layout) {
  final slots = <ShelfStorageSlot>[];
  final sortedShelves = layout.shelves.toList()
    ..sort((a, b) {
      final row = a.y.compareTo(b.y);
      return row != 0 ? row : a.x.compareTo(b.x);
    });

  for (final shelf in sortedShelves) {
    final access = _accessPointForShelf(layout, shelf);
    if (access == null) {
      continue;
    }
    slots.add(
      ShelfStorageSlot(
        id: 'shelf-${shelf.x}-${shelf.y}',
        shelfPosition: shelf,
        accessPoint: access,
        capacity: 4,
      ),
    );
  }
  return slots;
}

GridPoint? _accessPointForShelf(WarehouseLayout layout, GridPoint shelf) {
  final stationCells = layout.stations.map((station) => station.position).toSet();
  final parkingCells = layout.parkingPoints.toSet();
  final candidates = [
    GridPoint(shelf.x - 1, shelf.y),
    GridPoint(shelf.x + 1, shelf.y),
    GridPoint(shelf.x, shelf.y - 1),
    GridPoint(shelf.x, shelf.y + 1),
  ];

  for (final point in candidates) {
    if (!layout.isInside(point) ||
        layout.shelves.contains(point) ||
        layout.temporaryObstacles.contains(point) ||
        stationCells.contains(point) ||
        parkingCells.contains(point)) {
      continue;
    }
    return point;
  }
  return null;
}

_DraftValidation _validateDraft(WarehouseLayout layout) {
  final problems = <String>[];
  if (layout.stationsOfType(StationType.inbound).isEmpty) {
    problems.add('Add inbound');
  }
  if (layout.stationsOfType(StationType.packing).isEmpty) {
    problems.add('Add packing');
  }
  if (layout.stationsOfType(StationType.outbound).isEmpty) {
    problems.add('Add outbound');
  }
  if (layout.stationsOfType(StationType.charging).isEmpty) {
    problems.add('Add charger');
  }
  if (layout.parkingPoints.isEmpty) {
    problems.add('Add robot base');
  }
  if (layout.shelfStorageSlots.isEmpty) {
    problems.add('Add shelf with open side');
  }
  return _DraftValidation(problems);
}

class _DraftValidation {
  const _DraftValidation(this.problems);

  final List<String> problems;

  bool get canApply => problems.isEmpty;
}

extension on WarehouseStation {
  WarehouseStation copyWithId(String id) {
    return WarehouseStation(
      id: id,
      type: type,
      position: position,
      capacity: capacity,
      processingTicks: processingTicks,
    );
  }
}
