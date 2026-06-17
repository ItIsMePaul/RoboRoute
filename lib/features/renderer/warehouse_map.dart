import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../scenarios/scenario_models.dart';

class WarehouseMap extends StatefulWidget {
  const WarehouseMap({
    required this.state,
    required this.onRobotSelected,
    this.transformationController,
    this.onViewportInteraction,
    super.key,
  });

  final SimulationState state;
  final ValueChanged<String?> onRobotSelected;
  final TransformationController? transformationController;
  final VoidCallback? onViewportInteraction;

  @override
  State<WarehouseMap> createState() => _WarehouseMapState();
}

class _WarehouseMapState extends State<WarehouseMap> {
  WarehouseTextureSet? _textures;
  late final TransformationController _ownedTransformationController;

  TransformationController get _transformationController {
    return widget.transformationController ?? _ownedTransformationController;
  }

  @override
  void initState() {
    super.initState();
    _ownedTransformationController = TransformationController();
    _loadTextures();
  }

  Future<void> _loadTextures() async {
    final textures = await WarehouseTextureSet.load();
    if (!mounted) {
      textures.dispose();
      return;
    }
    setState(() {
      _textures = textures;
    });
  }

  @override
  void dispose() {
    _textures?.dispose();
    _ownedTransformationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cellSize = 40.0;
    final size = Size(
      widget.state.scenario.layout.width * cellSize,
      widget.state.scenario.layout.height * cellSize,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: const Color(0xff10181d),
        child: InteractiveViewer(
          transformationController: _transformationController,
          minScale: 0.4,
          maxScale: 3.2,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(300),
          onInteractionStart: (_) => widget.onViewportInteraction?.call(),
          child: GestureDetector(
            onTapUp: (details) {
              final point = GridPoint(
                (details.localPosition.dx / cellSize).floor(),
                (details.localPosition.dy / cellSize).floor(),
              );
              final robot = _robotAt(point);
              widget.onRobotSelected(robot?.id);
            },
            child: CustomPaint(
              size: size,
              painter: WarehousePainter(
                state: widget.state,
                cellSize: cellSize,
                textures: _textures,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Robot? _robotAt(GridPoint point) {
    for (final robot in widget.state.robots) {
      if (robot.position == point) {
        return robot;
      }
    }
    return null;
  }
}

class WarehouseTextureSet {
  const WarehouseTextureSet({
    required this.floor,
    required this.shelfRack,
    required this.temporaryObstacle,
    required this.inboundStation,
    required this.storageStation,
    required this.packingStation,
    required this.outboundStation,
    required this.chargingStation,
    required this.robotIdle,
  });

  final ui.Image? floor;
  final ui.Image? shelfRack;
  final ui.Image? temporaryObstacle;
  final ui.Image? inboundStation;
  final ui.Image? storageStation;
  final ui.Image? packingStation;
  final ui.Image? outboundStation;
  final ui.Image? chargingStation;
  final ui.Image? robotIdle;

  static Future<WarehouseTextureSet> load() async {
    return WarehouseTextureSet(
      floor: await _loadImage(
        'assets/texture_atlases/source_tiles/floor_concrete_01.png',
      ),
      shelfRack: await _loadImage(
        'assets/texture_atlases/source_tiles/shelf_rack.png',
      ),
      temporaryObstacle: await _loadImage(
        'assets/texture_atlases/source_tiles/temporary_obstacle.png',
      ),
      inboundStation: await _loadImage(
        'assets/texture_atlases/source_tiles/inbound_station.png',
      ),
      storageStation: await _loadImage(
        'assets/texture_atlases/source_tiles/storage_station.png',
      ),
      packingStation: await _loadImage(
        'assets/texture_atlases/source_tiles/packing_station.png',
      ),
      outboundStation: await _loadImage(
        'assets/texture_atlases/source_tiles/outbound_station.png',
      ),
      chargingStation: await _loadImage(
        'assets/texture_atlases/source_tiles/charging_station.png',
      ),
      robotIdle: await _loadImage(
        'assets/texture_atlases/source_tiles/robot_idle.png',
      ),
    );
  }

  static Future<ui.Image?> _loadImage(String path) async {
    try {
      final data = await rootBundle.load(path);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    for (final image in [
      floor,
      shelfRack,
      temporaryObstacle,
      inboundStation,
      storageStation,
      packingStation,
      outboundStation,
      chargingStation,
      robotIdle,
    ].whereType<ui.Image>()) {
      image.dispose();
    }
  }
}

class WarehousePainter extends CustomPainter {
  const WarehousePainter({
    required this.state,
    required this.cellSize,
    required this.textures,
  });

  final SimulationState state;
  final double cellSize;
  final WarehouseTextureSet? textures;

  @override
  void paint(Canvas canvas, Size size) {
    _drawFloor(canvas);
    _drawZones(canvas);
    _drawShelves(canvas);
    _drawStoredCargo(canvas);
    _drawTemporaryObstacles(canvas);
    if (state.showRoutes) {
      _drawRoutes(canvas);
    }
    if (state.showReservations) {
      _drawReservations(canvas);
    }
    _drawStations(canvas);
    _drawParkingBases(canvas);
    _drawRobots(canvas);
    _drawGrid(canvas, size);
  }

  void _drawFloor(Canvas canvas) {
    final floor = textures?.floor;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var y = 0; y < state.scenario.layout.height; y++) {
      for (var x = 0; x < state.scenario.layout.width; x++) {
        final rect = _rect(GridPoint(x, y)).deflate(0.5);
        if (floor != null) {
          _drawTexture(canvas, floor, rect);
          canvas.drawRect(
            rect,
            Paint()..color = const Color(0xff0d1519).withValues(alpha: 0.54),
          );
        } else {
          final shade = (x + y) % 2 == 0 ? 0xff162126 : 0xff121b20;
          paint.color = Color(shade);
          canvas.drawRect(rect, paint);
        }
      }
    }
  }

  void _drawZones(Canvas canvas) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final station in state.scenario.layout.stations) {
      paint.color = _stationColor(station.type).withValues(alpha: 0.18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          _rect(station.position).inflate(5),
          const Radius.circular(8),
        ),
        paint,
      );
    }
  }

  void _drawShelves(Canvas canvas) {
    final shelf = textures?.shelfRack;
    final paint = Paint()..style = PaintingStyle.fill;
    for (final point in state.scenario.layout.shelves) {
      final rect = _rect(point).deflate(3);
      if (shelf != null) {
        _drawTexture(canvas, shelf, rect);
        continue;
      }

      paint.color = const Color(0xff755f46);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        paint,
      );
      paint.color = const Color(0xffa98c62);
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 4, rect.top + 5, rect.width - 8, 5),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 4, rect.bottom - 10, rect.width - 8, 5),
        paint,
      );
    }
  }

  void _drawStoredCargo(Canvas canvas) {
    final counts = <String, int>{};
    final urgent = <String, bool>{};
    for (final item in state.cargo) {
      final slotId = item.currentStationId;
      if (slotId == null ||
          item.status == CargoStatus.inTransport ||
          item.status == CargoStatus.failed ||
          state.scenario.layout.shelfSlotById(slotId) == null) {
        continue;
      }
      counts[slotId] = (counts[slotId] ?? 0) + 1;
      urgent[slotId] = (urgent[slotId] ?? false) ||
          item.priority == CargoPriority.urgent;
    }

    final paint = Paint()..style = PaintingStyle.fill;
    for (final slot in state.scenario.layout.shelfStorageSlots) {
      final count = counts[slot.id] ?? 0;
      if (count == 0) {
        continue;
      }

      final shelfRect = _rect(slot.shelfPosition).deflate(9);
      final marker = Rect.fromLTWH(
        shelfRect.right - 13,
        shelfRect.top + 2,
        11,
        11,
      );
      paint.color = urgent[slot.id] == true
          ? const Color(0xffff5f46)
          : const Color(0xffffb14a);
      canvas.drawRRect(
        RRect.fromRectAndRadius(marker, const Radius.circular(2)),
        paint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(marker, const Radius.circular(2)),
        Paint()
          ..color = const Color(0xff05090c).withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );

      if (count > 1) {
        _drawBadge(canvas, shelfRect.topRight + const Offset(-3, 3), '$count');
      }
    }
  }

  void _drawTemporaryObstacles(Canvas canvas) {
    final obstacle = textures?.temporaryObstacle;
    final paint = Paint()..style = PaintingStyle.fill;
    for (final point in state.scenario.layout.temporaryObstacles) {
      final rect = _rect(point).deflate(obstacle == null ? 7 : 3);
      if (obstacle != null) {
        _drawTexture(canvas, obstacle, rect);
        continue;
      }

      paint.color = const Color(0xffc7523d);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(7)),
        paint,
      );
      paint.color = Colors.white.withValues(alpha: 0.7);
      canvas.drawLine(rect.topLeft, rect.bottomRight, paint..strokeWidth = 3);
      canvas.drawLine(rect.topRight, rect.bottomLeft, paint);
    }
  }

  void _drawStations(Canvas canvas) {
    final labelPainter = TextPainter(textDirection: TextDirection.ltr);
    for (final station in state.scenario.layout.stations) {
      final rect = _rect(station.position).deflate(2);
      final texture = _stationTexture(station.type);
      if (texture != null) {
        _drawTexture(canvas, texture, rect);
      } else {
        final paint = Paint()..color = _stationColor(station.type);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(8)),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(6), const Radius.circular(5)),
          Paint()..color = Colors.white.withValues(alpha: 0.18),
        );
      }

      labelPainter.text = TextSpan(
        text: _stationLabel(station.type),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          shadows: [
            Shadow(
              color: Color(0xaa1b2429),
              blurRadius: 2,
            ),
          ],
        ),
      );
      labelPainter.layout();
      labelPainter.paint(
        canvas,
        Offset(
          rect.center.dx - labelPainter.width / 2,
          rect.center.dy - labelPainter.height / 2,
        ),
      );

      if (state.showStationQueues) {
        final runtime = state.stationStates[station.id];
        final queue = runtime?.queue.length ?? 0;
        if (queue > 0) {
          _drawBadge(canvas, rect.topRight + const Offset(-6, -4), '$queue');
        }
      }
    }
  }

  void _drawRoutes(Canvas canvas) {
    final selectedRobotId = state.selectedRobotId;
    for (final robot in state.robots) {
      if (robot.route.isEmpty) {
        continue;
      }
      final selected = selectedRobotId == robot.id;
      final hasSelection = selectedRobotId != null;
      final paint = Paint()
        ..color = _robotColor(robot).withValues(
          alpha: hasSelection && !selected ? 0.16 : 0.52,
        )
        ..strokeWidth = selected ? 4 : 3
        ..strokeCap = StrokeCap.round;
      var previous = _center(robot.position);
      for (final point in robot.route.take(18)) {
        final next = _center(point);
        canvas.drawLine(previous, next, paint);
        previous = next;
      }
    }
  }

  void _drawReservations(Canvas canvas) {
    final paint = Paint()
      ..color = const Color(0xff323b4a).withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final entry in state.reservations.entries) {
      canvas.drawCircle(_center(entry.key), cellSize * 0.34, paint);
    }
  }

  void _drawParkingBases(Canvas canvas) {
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final fillPaint = Paint()
      ..color = const Color(0xff69717c).withValues(alpha: 0.14);
    final strokePaint = Paint()
      ..color = const Color(0xff69717c).withValues(alpha: 0.48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final point in state.scenario.layout.parkingPoints) {
      final rect = _rect(point).deflate(5);
      final shape = RRect.fromRectAndRadius(rect, const Radius.circular(7));
      canvas.drawRRect(shape, fillPaint);
      canvas.drawRRect(shape, strokePaint);

      textPainter.text = const TextSpan(
        text: 'B',
        style: TextStyle(
          color: Color(0xffa9b4ba),
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(
          rect.center.dx - textPainter.width / 2,
          rect.center.dy - textPainter.height / 2,
        ),
      );
    }
  }

  void _drawRobots(Canvas canvas) {
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (final robot in state.robots) {
      final center = _center(robot.position);
      final selected = state.selectedRobotId == robot.id;
      final bodyColor = _robotColor(robot);
      final angle = _robotAngle(robot);

      if (selected) {
        canvas.drawCircle(
          center,
          cellSize * 0.48,
          Paint()
            ..color = const Color(0xff0ad0a6).withValues(alpha: 0.56)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
      }

      final robotTexture = textures?.robotIdle;
      if (robotTexture != null) {
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(angle + pi / 2);
        _drawTexture(
          canvas,
          robotTexture,
          Rect.fromCenter(
            center: Offset.zero,
            width: cellSize * 0.92,
            height: cellSize * 0.92,
          ),
        );
        canvas.restore();
      } else {
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(angle);
        final body = Rect.fromCenter(
          center: Offset.zero,
          width: cellSize * 0.68,
          height: cellSize * 0.54,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(body, const Radius.circular(8)),
          Paint()..color = bodyColor,
        );
        canvas.drawCircle(
          Offset(body.right - 7, 0),
          4,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
        canvas.drawRect(
          Rect.fromLTWH(body.left + 5, body.top - 3, body.width - 10, 4),
          Paint()..color = const Color(0xff27323a),
        );
        canvas.restore();
      }

      if (robot.isCarryingCargo) {
        final marker = Rect.fromCenter(
          center: center,
          width: cellSize * 0.24,
          height: cellSize * 0.24,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(marker, const Radius.circular(3)),
          Paint()..color = const Color(0xff734bd1),
        );
      }

      textPainter.text = TextSpan(
        text: robot.id,
        style: const TextStyle(
          color: Color(0xffe8eef2),
          fontSize: 9,
          fontWeight: FontWeight.w900,
          shadows: [
            Shadow(
              color: Color(0xdd05090c),
              blurRadius: 3,
            ),
          ],
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(center.dx - textPainter.width / 2, center.dy + cellSize * 0.25),
      );

      if (state.showBattery) {
        _drawBattery(canvas, robot);
      }
    }
  }

  void _drawBattery(Canvas canvas, Robot robot) {
    final center = _center(robot.position);
    final rect = Rect.fromCenter(
      center: center + Offset(0, -cellSize * 0.42),
      width: cellSize * 0.58,
      height: 5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()..color = const Color(0xff05090c).withValues(alpha: 0.72),
    );
    final pct = (robot.battery / robot.energyCapacity).clamp(0, 1).toDouble();
    final fill = Rect.fromLTWH(rect.left, rect.top, rect.width * pct, rect.height);
    final color = pct < 0.2
        ? const Color(0xffd94b3d)
        : pct < 0.45
            ? const Color(0xffd99b2b)
            : const Color(0xff2f9e71);
    canvas.drawRRect(
      RRect.fromRectAndRadius(fill, const Radius.circular(3)),
      Paint()..color = color,
    );
  }

  void _drawGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (var x = 0; x <= state.scenario.layout.width; x++) {
      final dx = x * cellSize;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
    }
    for (var y = 0; y <= state.scenario.layout.height; y++) {
      final dy = y * cellSize;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
  }

  void _drawBadge(Canvas canvas, Offset center, String text) {
    canvas.drawCircle(center, 10, Paint()..color = const Color(0xffffb14a));
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xff1b1b1b),
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  void _drawTexture(Canvas canvas, ui.Image image, Rect rect) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()
        ..isAntiAlias = false
        ..filterQuality = FilterQuality.none,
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

  ui.Image? _stationTexture(StationType type) {
    return switch (type) {
      StationType.inbound => textures?.inboundStation,
      StationType.storage => textures?.storageStation,
      StationType.packing => textures?.packingStation,
      StationType.outbound => textures?.outboundStation,
      StationType.charging => textures?.chargingStation,
      StationType.parking => null,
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

  Color _robotColor(Robot robot) {
    return switch (robot.state) {
      RobotState.charging => const Color(0xff1f9fae),
      RobotState.emergencyStop => const Color(0xffc84536),
      RobotState.waitingForPath || RobotState.waitingForCharger =>
        const Color(0xffd99b2b),
      _ => robot.isCarryingCargo
          ? const Color(0xff734bd1)
          : const Color(0xff2c82c9),
    };
  }

  double _robotAngle(Robot robot) {
    if (robot.route.isEmpty) {
      return -pi / 2;
    }
    final next = robot.route.first;
    final dx = next.x - robot.position.x;
    final dy = next.y - robot.position.y;
    return atan2(dy, dx);
  }

  @override
  bool shouldRepaint(WarehousePainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.cellSize != cellSize ||
        oldDelegate.textures != textures;
  }
}
