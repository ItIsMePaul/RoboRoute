import 'dart:math';

import '../pathfinding/pathfinder.dart';
import 'scenario_models.dart';
import 'seeded_random.dart';

class ScenarioGenerator {
  ScenarioGenerator({Pathfinder? pathfinder})
      : _pathfinder = pathfinder ?? const Pathfinder();

  final Pathfinder _pathfinder;

  WarehouseScenario generate(ScenarioConfig config) {
    final normalized = _normalizeConfig(config);
    for (var attempt = 0; attempt < 8; attempt++) {
      final random = SeededRandom(normalized.seed + attempt * 9973);
      final layout = _createLayout(normalized, random, attempt);
      if (_isConnected(layout, normalized.diagonalMovement)) {
        final robots = _createRobots(normalized, layout, random);
        return WarehouseScenario(
          config: normalized.copyWith(
            id: 'scenario-${normalized.seed}-${normalized.preset.name}',
          ),
          layout: layout,
          robots: robots,
        );
      }
    }

    final safeConfig = normalized.copyWith(shelfDensity: 0.45);
    final random = SeededRandom(safeConfig.seed);
    final layout = _createLayout(safeConfig, random, 99);
    return WarehouseScenario(
      config: safeConfig.copyWith(id: 'scenario-${safeConfig.seed}-safe'),
      layout: layout,
      robots: _createRobots(safeConfig, layout, random),
    );
  }

  WarehouseScenario buildEditedScenario({
    required ScenarioConfig config,
    required WarehouseLayout layout,
  }) {
    final preparedLayout = withShelfStorageSlots(layout);
    final chargerCount =
        preparedLayout.stationsOfType(StationType.charging).length;
    final editedConfig = config.copyWith(
      id: 'scenario-${config.seed}-custom',
      name: config.name,
      width: preparedLayout.width,
      height: preparedLayout.height,
      robotCount: config.robotCount,
      chargerCount: chargerCount,
    );
    return WarehouseScenario(
      config: editedConfig,
      layout: preparedLayout,
      robots: _createRobots(
        editedConfig,
        preparedLayout,
        SeededRandom(editedConfig.seed),
      ),
    );
  }

  WarehouseLayout withShelfStorageSlots(WarehouseLayout layout) {
    return layout.copyWith(
      shelfStorageSlots: _createShelfStorageSlots(
        width: layout.width,
        height: layout.height,
        shelves: layout.shelves,
        stations: layout.stations,
        parkingPoints: layout.parkingPoints,
        temporaryObstacles: layout.temporaryObstacles,
      ),
    );
  }

  ScenarioConfig _normalizeConfig(ScenarioConfig config) {
    final size = switch (config.preset) {
      WarehousePreset.small => const (width: 22, height: 14),
      WarehousePreset.medium => const (width: 30, height: 20),
      WarehousePreset.large => const (width: 42, height: 28),
    };
    return config.copyWith(width: size.width, height: size.height);
  }

  WarehouseLayout _createLayout(
    ScenarioConfig config,
    SeededRandom random,
    int attempt,
  ) {
    final shelves = <GridPoint>{};
    final reserved = <GridPoint>{};

    final stations = _createStations(config, random);
    for (final station in stations) {
      reserved.add(station.position);
      reserved.addAll(_neighborsAround(station.position));
    }

    final parkingPoints = _createParking(config, random, reserved);
    for (final point in parkingPoints) {
      reserved.add(point);
      reserved.addAll(_cardinalAround(point));
    }

    final rowGap = config.preset == WarehousePreset.large ? 5 : 4;
    final verticalGap = config.preset == WarehousePreset.small ? 5 : 6;
    for (var x = 4; x < config.width - 4; x += rowGap) {
      for (var y = 2; y < config.height - 2; y++) {
        final corridorGap = y % verticalGap == 0;
        final densityGate = random.nextDouble() <= config.shelfDensity;
        final point = GridPoint(x, y);
        if (!corridorGap && densityGate && !reserved.contains(point)) {
          shelves.add(point);
        }
      }
    }

    final temporaryObstacles = <GridPoint>{};
    if (config.dynamicEventsEnabled) {
      final obstacleBudget =
          (config.width * config.height * config.temporaryObstacleProbability)
              .round();
      for (var i = 0; i < obstacleBudget; i++) {
        final point = GridPoint(
          2 + random.nextInt(config.width - 4),
          2 + random.nextInt(config.height - 4),
        );
        if (!reserved.contains(point) && !shelves.contains(point)) {
          temporaryObstacles.add(point);
        }
      }
    }

    final shelfStorageSlots = _createShelfStorageSlots(
      width: config.width,
      height: config.height,
      shelves: shelves,
      stations: stations,
      parkingPoints: parkingPoints,
      temporaryObstacles: temporaryObstacles,
    );

    return WarehouseLayout(
      width: config.width,
      height: config.height,
      shelves: shelves,
      temporaryObstacles: temporaryObstacles,
      stations: stations,
      parkingPoints: parkingPoints,
      shelfStorageSlots: shelfStorageSlots,
    );
  }

  List<WarehouseStation> _createStations(
    ScenarioConfig config,
    SeededRandom random,
  ) {
    final reserved = <GridPoint>{};

    GridPoint reserve(GridPoint point) {
      reserved.add(point);
      reserved.addAll(_neighborsAround(point));
      return point;
    }

    final inbound = reserve(
      GridPoint(1, _edgeDoorY(config, random)),
    );
    final outbound = reserve(
      GridPoint(config.width - 2, _edgeDoorY(config, random)),
    );

    final packingCandidates = _interiorCandidates(
      config,
      minX: (config.width * 0.54).floor(),
      maxX: config.width - 5,
      minY: 3,
      maxY: config.height - 4,
    );

    final packing = reserve(
      _pickOpenPoint(
        candidates: packingCandidates,
        reserved: reserved,
        random: random,
        minDistance: 5,
        fallback: GridPoint(config.width * 2 ~/ 3, config.height ~/ 2),
      ),
    );

    final chargers = <WarehouseStation>[];
    final chargerCandidates = _perimeterCandidates(config);
    for (var i = 0; i < config.chargerCount; i++) {
      final point = reserve(
        _pickOpenPoint(
          candidates: chargerCandidates,
          reserved: reserved,
          random: random,
          minDistance: 4,
          fallback: GridPoint(
            (2 + i * 4).clamp(1, config.width - 2).toInt(),
            config.height - 2,
          ),
        ),
      );
      chargers.add(
        WarehouseStation(
          id: 'charger-${i + 1}',
          type: StationType.charging,
          position: point,
          capacity: 1,
          processingTicks: 0,
        ),
      );
    }

    return [
      WarehouseStation(
        id: 'inbound-1',
        type: StationType.inbound,
        position: inbound,
        capacity: 4,
        processingTicks: 3,
      ),
      WarehouseStation(
        id: 'packing-1',
        type: StationType.packing,
        position: packing,
        capacity: 3,
        processingTicks: 6,
      ),
      WarehouseStation(
        id: 'outbound-1',
        type: StationType.outbound,
        position: outbound,
        capacity: 5,
        processingTicks: 2,
      ),
      ...chargers,
    ];
  }

  List<ShelfStorageSlot> _createShelfStorageSlots({
    required int width,
    required int height,
    required Set<GridPoint> shelves,
    required List<WarehouseStation> stations,
    required List<GridPoint> parkingPoints,
    required Set<GridPoint> temporaryObstacles,
  }) {
    final stationCells = stations.map((station) => station.position).toSet();
    final parkingCells = parkingPoints.toSet();
    final slots = <ShelfStorageSlot>[];
    final sortedShelves = shelves.toList()
      ..sort((a, b) {
        final row = a.y.compareTo(b.y);
        return row != 0 ? row : a.x.compareTo(b.x);
      });

    for (final shelf in sortedShelves) {
      final accessPoint = _shelfAccessPoint(
        shelf: shelf,
        width: width,
        height: height,
        shelves: shelves,
        temporaryObstacles: temporaryObstacles,
        stationCells: stationCells,
        parkingCells: parkingCells,
      );
      if (accessPoint == null) {
        continue;
      }
      slots.add(
        ShelfStorageSlot(
          id: 'shelf-${shelf.x}-${shelf.y}',
          shelfPosition: shelf,
          accessPoint: accessPoint,
          capacity: 4,
        ),
      );
    }

    return slots;
  }

  GridPoint? _shelfAccessPoint({
    required GridPoint shelf,
    required int width,
    required int height,
    required Set<GridPoint> shelves,
    required Set<GridPoint> temporaryObstacles,
    required Set<GridPoint> stationCells,
    required Set<GridPoint> parkingCells,
  }) {
    final candidates = [
      GridPoint(shelf.x - 1, shelf.y),
      GridPoint(shelf.x + 1, shelf.y),
      GridPoint(shelf.x, shelf.y - 1),
      GridPoint(shelf.x, shelf.y + 1),
    ];

    for (final point in candidates) {
      if (point.x < 0 ||
          point.y < 0 ||
          point.x >= width ||
          point.y >= height ||
          shelves.contains(point) ||
          temporaryObstacles.contains(point) ||
          stationCells.contains(point) ||
          parkingCells.contains(point)) {
        continue;
      }
      return point;
    }
    return null;
  }

  List<GridPoint> _createParking(
    ScenarioConfig config,
    SeededRandom random,
    Set<GridPoint> reserved,
  ) {
    final points = <GridPoint>[];
    final candidateLanes = _parkingCandidateLanes(config);
    final candidates = [
      for (final lane in candidateLanes) ...lane,
    ];
    for (var i = 0; i < config.robotCount; i++) {
      final preferredLane = candidateLanes[i % candidateLanes.length];
      final fallback = GridPoint(
        (2 + i * 3).clamp(1, config.width - 2).toInt(),
        1 + (i % 2),
      );
      final point = _tryPickOpenPoint(
            candidates: preferredLane,
            reserved: reserved,
            random: random,
            minDistance: 3,
          ) ??
          _pickOpenPoint(
            candidates: candidates,
            reserved: reserved,
            random: random,
            minDistance: 3,
            fallback: fallback,
          );
      points.add(point);
      reserved.add(point);
      reserved.addAll(_cardinalAround(point));
    }
    return points;
  }

  int _edgeDoorY(ScenarioConfig config, SeededRandom random) {
    final minY = 2;
    final maxY = config.height - 3;
    if (maxY <= minY) {
      return config.height ~/ 2;
    }
    return minY + random.nextInt(maxY - minY + 1);
  }

  List<GridPoint> _interiorCandidates(
    ScenarioConfig config, {
    required int minX,
    required int maxX,
    required int minY,
    required int maxY,
  }) {
    final points = <GridPoint>[];
    for (var y = minY.clamp(1, config.height - 2).toInt();
        y <= maxY.clamp(1, config.height - 2);
        y++) {
      for (var x = minX.clamp(1, config.width - 2).toInt();
          x <= maxX.clamp(1, config.width - 2);
          x++) {
        points.add(GridPoint(x, y));
      }
    }
    return points;
  }

  List<GridPoint> _perimeterCandidates(ScenarioConfig config) {
    final points = <GridPoint>[];

    void add(GridPoint point) {
      if (!points.contains(point)) {
        points.add(point);
      }
    }

    for (var x = 2; x < config.width - 2; x += 3) {
      add(GridPoint(x, 1));
      add(GridPoint(x, config.height - 2));
    }
    for (var y = 3; y < config.height - 3; y += 3) {
      add(GridPoint(1, y));
      add(GridPoint(config.width - 2, y));
    }
    return points;
  }

  List<List<GridPoint>> _parkingCandidateLanes(ScenarioConfig config) {
    final lanes = <List<GridPoint>>[];

    void addLane(Iterable<GridPoint> points) {
      final lane = <GridPoint>[];
      for (final point in points) {
        if (!lane.contains(point)) {
          lane.add(point);
        }
      }
      if (lane.isNotEmpty) {
        lanes.add(lane);
      }
    }

    Iterable<GridPoint> horizontalLane(int y) sync* {
      if (y <= 0 || y >= config.height - 1) {
        return;
      }
      for (var x = 2; x < config.width - 2; x += 3) {
        yield GridPoint(x, y);
      }
    }

    Iterable<GridPoint> verticalLane(int x) sync* {
      if (x <= 0 || x >= config.width - 1) {
        return;
      }
      for (var y = 3; y < config.height - 3; y += 3) {
        yield GridPoint(x, y);
      }
    }

    addLane(horizontalLane(1));
    addLane(horizontalLane(config.height - 2));
    addLane(verticalLane(2));
    addLane(verticalLane(config.width - 3));
    addLane(horizontalLane(2));
    addLane(horizontalLane(config.height - 3));

    return lanes;
  }

  GridPoint _pickOpenPoint({
    required List<GridPoint> candidates,
    required Set<GridPoint> reserved,
    required SeededRandom random,
    required int minDistance,
    required GridPoint fallback,
  }) {
    if (candidates.isEmpty) {
      return fallback;
    }

    final preferred = _tryPickOpenPoint(
      candidates: candidates,
      reserved: reserved,
      random: random,
      minDistance: minDistance,
    );
    if (preferred != null) {
      return preferred;
    }

    for (final point in candidates) {
      if (_isOpenPoint(point, reserved, max(1, minDistance - 1))) {
        return point;
      }
    }

    for (final point in candidates) {
      if (!reserved.contains(point)) {
        return point;
      }
    }

    return fallback;
  }

  GridPoint? _tryPickOpenPoint({
    required List<GridPoint> candidates,
    required Set<GridPoint> reserved,
    required SeededRandom random,
    required int minDistance,
  }) {
    if (candidates.isEmpty) {
      return null;
    }

    for (var i = 0; i < candidates.length * 3; i++) {
      final point = candidates[random.nextInt(candidates.length)];
      if (_isOpenPoint(point, reserved, minDistance)) {
        return point;
      }
    }

    return null;
  }

  bool _isOpenPoint(
    GridPoint point,
    Set<GridPoint> reserved,
    int minDistance,
  ) {
    if (reserved.contains(point)) {
      return false;
    }
    for (final other in reserved) {
      if (point.manhattanDistance(other) < minDistance) {
        return false;
      }
    }
    return true;
  }

  List<Robot> _createRobots(
    ScenarioConfig config,
    WarehouseLayout layout,
    SeededRandom random,
  ) {
    final robots = <Robot>[];
    if (layout.parkingPoints.isEmpty) {
      return robots;
    }
    for (var i = 0; i < config.robotCount; i++) {
      final minBattery = config.energy.initialBatteryMin;
      final maxBattery = config.energy.initialBatteryMax;
      final battery =
          minBattery +
              random.nextInt((maxBattery - minBattery).clamp(1, 100).toInt());
      robots.add(
        Robot(
          id: 'R-${(i + 1).toString().padLeft(2, '0')}',
          position: layout.parkingPoints[i % layout.parkingPoints.length],
          route: const [],
          state: RobotState.idle,
          battery: battery.toDouble(),
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      );
    }
    return robots;
  }

  bool _isConnected(WarehouseLayout layout, bool allowDiagonal) {
    final stations = layout.stations
        .where((station) => station.type != StationType.charging)
        .toList();
    if (stations.length < 3) {
      return false;
    }
    final start = stations.first.position;
    for (final station in stations.skip(1)) {
      final result = _pathfinder.findPath(
        layout: layout,
        start: start,
        goal: station.position,
        allowDiagonal: allowDiagonal,
      );
      if (!result.found && start != station.position) {
        return false;
      }
    }
    return true;
  }

  Iterable<GridPoint> _neighborsAround(GridPoint point) sync* {
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        yield GridPoint(point.x + dx, point.y + dy);
      }
    }
  }

  Iterable<GridPoint> _cardinalAround(GridPoint point) sync* {
    yield point;
    yield GridPoint(point.x, point.y - 1);
    yield GridPoint(point.x + 1, point.y);
    yield GridPoint(point.x, point.y + 1);
    yield GridPoint(point.x - 1, point.y);
  }
}
