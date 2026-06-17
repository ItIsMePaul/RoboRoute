import 'dart:convert';
import 'dart:math';

enum WarehousePreset { small, medium, large }

enum CellKind { floor, shelf, temporaryObstacle }

enum StationType { inbound, storage, packing, outbound, charging, parking }

enum RobotState {
  idle,
  returningToBase,
  movingToPickup,
  loading,
  movingToDestination,
  unloading,
  movingToCharger,
  waitingForCharger,
  charging,
  waitingForPath,
  emergencyStop,
}

enum CargoPriority { standard, urgent }

enum CargoWorkflow { standard, urgent, storageOnly }

enum CargoStatus { waiting, inTransport, processing, completed, failed }

enum TaskState {
  waiting,
  assigned,
  robotMovingToPickup,
  cargoInTransport,
  delivered,
  processing,
  completed,
  blocked,
  cancelled,
  failed,
}

enum SimulationEventType {
  cargoCreated,
  taskCreated,
  taskAssigned,
  cargoPickedUp,
  cargoDelivered,
  stationProcessing,
  routeReplanned,
  routeBlocked,
  chargingStarted,
  chargingCompleted,
  temporaryObstacleCreated,
  robotReturnedToBase,
  emergencyStop,
}

class GridPoint {
  const GridPoint(this.x, this.y);

  final int x;
  final int y;

  Map<String, Object?> toJson() => {'x': x, 'y': y};

  factory GridPoint.fromJson(Map<String, Object?> json) {
    return GridPoint(json['x'] as int, json['y'] as int);
  }

  int manhattanDistance(GridPoint other) {
    return (x - other.x).abs() + (y - other.y).abs();
  }

  double octileDistance(GridPoint other) {
    final dx = (x - other.x).abs();
    final dy = (y - other.y).abs();
    final diagonal = min(dx, dy);
    final straight = max(dx, dy) - diagonal;
    return diagonal * 1.4 + straight;
  }

  @override
  bool operator ==(Object other) {
    return other is GridPoint && other.x == x && other.y == y;
  }

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

class EnergyConfig {
  const EnergyConfig({
    this.initialBatteryMin = 45,
    this.initialBatteryMax = 100,
    this.moveCost = 0.85,
    this.diagonalMoveCost = 1.2,
    this.loadedMoveMultiplier = 1.35,
    this.actionCost = 0.2,
    this.waitCost = 0.06,
    this.chargeRate = 4.5,
    this.safetyReserve = 12,
    this.lowBatteryThreshold = 26,
    this.opportunisticChargeThreshold = 82,
  });

  final int initialBatteryMin;
  final int initialBatteryMax;
  final double moveCost;
  final double diagonalMoveCost;
  final double loadedMoveMultiplier;
  final double actionCost;
  final double waitCost;
  final double chargeRate;
  final double safetyReserve;
  final double lowBatteryThreshold;
  final double opportunisticChargeThreshold;

  EnergyConfig copyWith({
    int? initialBatteryMin,
    int? initialBatteryMax,
    double? moveCost,
    double? diagonalMoveCost,
    double? loadedMoveMultiplier,
    double? actionCost,
    double? waitCost,
    double? chargeRate,
    double? safetyReserve,
    double? lowBatteryThreshold,
    double? opportunisticChargeThreshold,
  }) {
    return EnergyConfig(
      initialBatteryMin: initialBatteryMin ?? this.initialBatteryMin,
      initialBatteryMax: initialBatteryMax ?? this.initialBatteryMax,
      moveCost: moveCost ?? this.moveCost,
      diagonalMoveCost: diagonalMoveCost ?? this.diagonalMoveCost,
      loadedMoveMultiplier:
          loadedMoveMultiplier ?? this.loadedMoveMultiplier,
      actionCost: actionCost ?? this.actionCost,
      waitCost: waitCost ?? this.waitCost,
      chargeRate: chargeRate ?? this.chargeRate,
      safetyReserve: safetyReserve ?? this.safetyReserve,
      lowBatteryThreshold: lowBatteryThreshold ?? this.lowBatteryThreshold,
      opportunisticChargeThreshold:
          opportunisticChargeThreshold ?? this.opportunisticChargeThreshold,
    );
  }

  Map<String, Object?> toJson() => {
        'initialBatteryMin': initialBatteryMin,
        'initialBatteryMax': initialBatteryMax,
        'moveCost': moveCost,
        'diagonalMoveCost': diagonalMoveCost,
        'loadedMoveMultiplier': loadedMoveMultiplier,
        'actionCost': actionCost,
        'waitCost': waitCost,
        'chargeRate': chargeRate,
        'safetyReserve': safetyReserve,
        'lowBatteryThreshold': lowBatteryThreshold,
        'opportunisticChargeThreshold': opportunisticChargeThreshold,
      };

  factory EnergyConfig.fromJson(Map<String, Object?> json) {
    return EnergyConfig(
      initialBatteryMin: json['initialBatteryMin'] as int? ?? 45,
      initialBatteryMax: json['initialBatteryMax'] as int? ?? 100,
      moveCost: (json['moveCost'] as num?)?.toDouble() ?? 0.85,
      diagonalMoveCost: (json['diagonalMoveCost'] as num?)?.toDouble() ?? 1.2,
      loadedMoveMultiplier:
          (json['loadedMoveMultiplier'] as num?)?.toDouble() ?? 1.35,
      actionCost: (json['actionCost'] as num?)?.toDouble() ?? 0.2,
      waitCost: (json['waitCost'] as num?)?.toDouble() ?? 0.06,
      chargeRate: (json['chargeRate'] as num?)?.toDouble() ?? 4.5,
      safetyReserve: (json['safetyReserve'] as num?)?.toDouble() ?? 12,
      lowBatteryThreshold:
          (json['lowBatteryThreshold'] as num?)?.toDouble() ?? 26,
      opportunisticChargeThreshold:
          (json['opportunisticChargeThreshold'] as num?)?.toDouble() ?? 82,
    );
  }
}

class ScenarioConfig {
  const ScenarioConfig({
    required this.id,
    required this.name,
    required this.seed,
    required this.width,
    required this.height,
    required this.preset,
    required this.robotCount,
    required this.chargerCount,
    required this.initialCargoCount,
    required this.cargoArrivalInterval,
    required this.urgentCargoProbability,
    required this.shelfDensity,
    required this.temporaryObstacleProbability,
    required this.simulationDuration,
    required this.simulationSpeed,
    required this.diagonalMovement,
    required this.dynamicEventsEnabled,
    required this.energy,
  });

  final String id;
  final String name;
  final int seed;
  final int width;
  final int height;
  final WarehousePreset preset;
  final int robotCount;
  final int chargerCount;
  final int initialCargoCount;
  final int cargoArrivalInterval;
  final double urgentCargoProbability;
  final double shelfDensity;
  final double temporaryObstacleProbability;
  final int simulationDuration;
  final int simulationSpeed;
  final bool diagonalMovement;
  final bool dynamicEventsEnabled;
  final EnergyConfig energy;

  ScenarioConfig copyWith({
    String? id,
    String? name,
    int? seed,
    int? width,
    int? height,
    WarehousePreset? preset,
    int? robotCount,
    int? chargerCount,
    int? initialCargoCount,
    int? cargoArrivalInterval,
    double? urgentCargoProbability,
    double? shelfDensity,
    double? temporaryObstacleProbability,
    int? simulationDuration,
    int? simulationSpeed,
    bool? diagonalMovement,
    bool? dynamicEventsEnabled,
    EnergyConfig? energy,
  }) {
    return ScenarioConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      seed: seed ?? this.seed,
      width: width ?? this.width,
      height: height ?? this.height,
      preset: preset ?? this.preset,
      robotCount: robotCount ?? this.robotCount,
      chargerCount: chargerCount ?? this.chargerCount,
      initialCargoCount: initialCargoCount ?? this.initialCargoCount,
      cargoArrivalInterval:
          cargoArrivalInterval ?? this.cargoArrivalInterval,
      urgentCargoProbability:
          urgentCargoProbability ?? this.urgentCargoProbability,
      shelfDensity: shelfDensity ?? this.shelfDensity,
      temporaryObstacleProbability:
          temporaryObstacleProbability ?? this.temporaryObstacleProbability,
      simulationDuration: simulationDuration ?? this.simulationDuration,
      simulationSpeed: simulationSpeed ?? this.simulationSpeed,
      diagonalMovement: diagonalMovement ?? this.diagonalMovement,
      dynamicEventsEnabled: dynamicEventsEnabled ?? this.dynamicEventsEnabled,
      energy: energy ?? this.energy,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'seed': seed,
        'width': width,
        'height': height,
        'preset': preset.name,
        'robotCount': robotCount,
        'chargerCount': chargerCount,
        'initialCargoCount': initialCargoCount,
        'cargoArrivalInterval': cargoArrivalInterval,
        'urgentCargoProbability': urgentCargoProbability,
        'shelfDensity': shelfDensity,
        'temporaryObstacleProbability': temporaryObstacleProbability,
        'simulationDuration': simulationDuration,
        'simulationSpeed': simulationSpeed,
        'diagonalMovement': diagonalMovement,
        'dynamicEventsEnabled': dynamicEventsEnabled,
        'energy': energy.toJson(),
      };

  factory ScenarioConfig.fromJson(Map<String, Object?> json) {
    return ScenarioConfig(
      id: json['id'] as String,
      name: json['name'] as String,
      seed: json['seed'] as int,
      width: json['width'] as int,
      height: json['height'] as int,
      preset: WarehousePreset.values.byName(json['preset'] as String),
      robotCount: json['robotCount'] as int,
      chargerCount: json['chargerCount'] as int,
      initialCargoCount: json['initialCargoCount'] as int,
      cargoArrivalInterval: json['cargoArrivalInterval'] as int,
      urgentCargoProbability:
          (json['urgentCargoProbability'] as num).toDouble(),
      shelfDensity: (json['shelfDensity'] as num).toDouble(),
      temporaryObstacleProbability:
          (json['temporaryObstacleProbability'] as num).toDouble(),
      simulationDuration: json['simulationDuration'] as int,
      simulationSpeed: json['simulationSpeed'] as int,
      diagonalMovement: json['diagonalMovement'] as bool,
      dynamicEventsEnabled: json['dynamicEventsEnabled'] as bool,
      energy: EnergyConfig.fromJson(
        (json['energy'] as Map).cast<String, Object?>(),
      ),
    );
  }

  static ScenarioConfig defaults() {
    return const ScenarioConfig(
      id: 'scenario-balanced',
      name: 'Balanced seed demo',
      seed: 4217,
      width: 28,
      height: 18,
      preset: WarehousePreset.medium,
      robotCount: 6,
      chargerCount: 2,
      initialCargoCount: 8,
      cargoArrivalInterval: 12,
      urgentCargoProbability: 0.18,
      shelfDensity: 0.64,
      temporaryObstacleProbability: 0.015,
      simulationDuration: 900,
      simulationSpeed: 4,
      diagonalMovement: true,
      dynamicEventsEnabled: true,
      energy: EnergyConfig(),
    );
  }
}

class WarehouseStation {
  const WarehouseStation({
    required this.id,
    required this.type,
    required this.position,
    required this.capacity,
    required this.processingTicks,
  });

  final String id;
  final StationType type;
  final GridPoint position;
  final int capacity;
  final int processingTicks;

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'position': position.toJson(),
        'capacity': capacity,
        'processingTicks': processingTicks,
      };

  factory WarehouseStation.fromJson(Map<String, Object?> json) {
    return WarehouseStation(
      id: json['id'] as String,
      type: StationType.values.byName(json['type'] as String),
      position: GridPoint.fromJson(
        (json['position'] as Map).cast<String, Object?>(),
      ),
      capacity: json['capacity'] as int,
      processingTicks: json['processingTicks'] as int,
    );
  }
}

class ShelfStorageSlot {
  const ShelfStorageSlot({
    required this.id,
    required this.shelfPosition,
    required this.accessPoint,
    required this.capacity,
  });

  final String id;
  final GridPoint shelfPosition;
  final GridPoint accessPoint;
  final int capacity;

  Map<String, Object?> toJson() => {
        'id': id,
        'shelfPosition': shelfPosition.toJson(),
        'accessPoint': accessPoint.toJson(),
        'capacity': capacity,
      };

  factory ShelfStorageSlot.fromJson(Map<String, Object?> json) {
    return ShelfStorageSlot(
      id: json['id'] as String,
      shelfPosition: GridPoint.fromJson(
        (json['shelfPosition'] as Map).cast<String, Object?>(),
      ),
      accessPoint: GridPoint.fromJson(
        (json['accessPoint'] as Map).cast<String, Object?>(),
      ),
      capacity: json['capacity'] as int? ?? 4,
    );
  }
}

class WarehouseLayout {
  const WarehouseLayout({
    required this.width,
    required this.height,
    required this.shelves,
    required this.temporaryObstacles,
    required this.stations,
    required this.parkingPoints,
    this.shelfStorageSlots = const [],
  });

  final int width;
  final int height;
  final Set<GridPoint> shelves;
  final Set<GridPoint> temporaryObstacles;
  final List<WarehouseStation> stations;
  final List<GridPoint> parkingPoints;
  final List<ShelfStorageSlot> shelfStorageSlots;

  Iterable<GridPoint> get blockedCells => shelves.followedBy(temporaryObstacles);

  bool isInside(GridPoint point) {
    return point.x >= 0 && point.y >= 0 && point.x < width && point.y < height;
  }

  bool isBlocked(GridPoint point) {
    return shelves.contains(point) || temporaryObstacles.contains(point);
  }

  WarehouseStation? stationAt(GridPoint point) {
    for (final station in stations) {
      if (station.position == point) {
        return station;
      }
    }
    return null;
  }

  List<WarehouseStation> stationsOfType(StationType type) {
    return stations.where((station) => station.type == type).toList();
  }

  ShelfStorageSlot? shelfSlotById(String id) {
    for (final slot in shelfStorageSlots) {
      if (slot.id == id) {
        return slot;
      }
    }
    return null;
  }

  WarehouseLayout copyWith({
    int? width,
    int? height,
    Set<GridPoint>? shelves,
    Set<GridPoint>? temporaryObstacles,
    List<WarehouseStation>? stations,
    List<GridPoint>? parkingPoints,
    List<ShelfStorageSlot>? shelfStorageSlots,
  }) {
    return WarehouseLayout(
      width: width ?? this.width,
      height: height ?? this.height,
      shelves: shelves ?? this.shelves,
      temporaryObstacles: temporaryObstacles ?? this.temporaryObstacles,
      stations: stations ?? this.stations,
      parkingPoints: parkingPoints ?? this.parkingPoints,
      shelfStorageSlots: shelfStorageSlots ?? this.shelfStorageSlots,
    );
  }

  Map<String, Object?> toJson() => {
        'width': width,
        'height': height,
        'shelves': shelves.map((point) => point.toJson()).toList(),
        'temporaryObstacles':
            temporaryObstacles.map((point) => point.toJson()).toList(),
        'stations': stations.map((station) => station.toJson()).toList(),
        'parkingPoints': parkingPoints.map((point) => point.toJson()).toList(),
        'shelfStorageSlots':
            shelfStorageSlots.map((slot) => slot.toJson()).toList(),
      };

  factory WarehouseLayout.fromJson(Map<String, Object?> json) {
    Set<GridPoint> readPoints(String key) {
      return ((json[key] as List?) ?? const [])
          .map(
            (item) =>
                GridPoint.fromJson((item as Map).cast<String, Object?>()),
          )
          .toSet();
    }

    return WarehouseLayout(
      width: json['width'] as int,
      height: json['height'] as int,
      shelves: readPoints('shelves'),
      temporaryObstacles: readPoints('temporaryObstacles'),
      stations: ((json['stations'] as List?) ?? const [])
          .map(
            (item) => WarehouseStation.fromJson(
              (item as Map).cast<String, Object?>(),
            ),
          )
          .toList(),
      parkingPoints: ((json['parkingPoints'] as List?) ?? const [])
          .map(
            (item) =>
                GridPoint.fromJson((item as Map).cast<String, Object?>()),
          )
          .toList(),
      shelfStorageSlots: ((json['shelfStorageSlots'] as List?) ?? const [])
          .map(
            (item) => ShelfStorageSlot.fromJson(
              (item as Map).cast<String, Object?>(),
            ),
          )
          .toList(),
    );
  }
}

class Robot {
  const Robot({
    required this.id,
    required this.position,
    required this.route,
    required this.state,
    required this.battery,
    required this.energyCapacity,
    required this.totalTravelledDistance,
    required this.loadedTravelledDistance,
    required this.emptyTravelledDistance,
    required this.totalEnergyConsumed,
    required this.completedTaskCount,
    this.currentTaskId,
    this.carriedCargoId,
    this.assignedChargerId,
    this.waitingTicks = 0,
    this.trafficCooldownTicks = 0,
  });

  final String id;
  final GridPoint position;
  final List<GridPoint> route;
  final RobotState state;
  final String? currentTaskId;
  final String? carriedCargoId;
  final String? assignedChargerId;
  final double battery;
  final double energyCapacity;
  final double totalTravelledDistance;
  final double loadedTravelledDistance;
  final double emptyTravelledDistance;
  final double totalEnergyConsumed;
  final int completedTaskCount;
  final int waitingTicks;
  final int trafficCooldownTicks;

  bool get isAvailable {
    final freeToDispatch = currentTaskId == null &&
        carriedCargoId == null &&
        assignedChargerId == null;
    return freeToDispatch &&
        trafficCooldownTicks == 0 &&
        (state == RobotState.idle ||
            state == RobotState.returningToBase ||
            state == RobotState.waitingForPath);
  }

  bool get isCarryingCargo => carriedCargoId != null;

  Robot copyWith({
    GridPoint? position,
    List<GridPoint>? route,
    RobotState? state,
    Object? currentTaskId = _sentinel,
    Object? carriedCargoId = _sentinel,
    Object? assignedChargerId = _sentinel,
    double? battery,
    double? energyCapacity,
    double? totalTravelledDistance,
    double? loadedTravelledDistance,
    double? emptyTravelledDistance,
    double? totalEnergyConsumed,
    int? completedTaskCount,
    int? waitingTicks,
    int? trafficCooldownTicks,
  }) {
    return Robot(
      id: id,
      position: position ?? this.position,
      route: route ?? this.route,
      state: state ?? this.state,
      currentTaskId: identical(currentTaskId, _sentinel)
          ? this.currentTaskId
          : currentTaskId as String?,
      carriedCargoId: identical(carriedCargoId, _sentinel)
          ? this.carriedCargoId
          : carriedCargoId as String?,
      assignedChargerId: identical(assignedChargerId, _sentinel)
          ? this.assignedChargerId
          : assignedChargerId as String?,
      battery: battery ?? this.battery,
      energyCapacity: energyCapacity ?? this.energyCapacity,
      totalTravelledDistance:
          totalTravelledDistance ?? this.totalTravelledDistance,
      loadedTravelledDistance:
          loadedTravelledDistance ?? this.loadedTravelledDistance,
      emptyTravelledDistance:
          emptyTravelledDistance ?? this.emptyTravelledDistance,
      totalEnergyConsumed: totalEnergyConsumed ?? this.totalEnergyConsumed,
      completedTaskCount: completedTaskCount ?? this.completedTaskCount,
      waitingTicks: waitingTicks ?? this.waitingTicks,
      trafficCooldownTicks:
          trafficCooldownTicks ?? this.trafficCooldownTicks,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'position': position.toJson(),
        'route': route.map((point) => point.toJson()).toList(),
        'state': state.name,
        'currentTaskId': currentTaskId,
        'carriedCargoId': carriedCargoId,
        'assignedChargerId': assignedChargerId,
        'battery': battery,
        'energyCapacity': energyCapacity,
        'totalTravelledDistance': totalTravelledDistance,
        'loadedTravelledDistance': loadedTravelledDistance,
        'emptyTravelledDistance': emptyTravelledDistance,
        'totalEnergyConsumed': totalEnergyConsumed,
        'completedTaskCount': completedTaskCount,
        'waitingTicks': waitingTicks,
        'trafficCooldownTicks': trafficCooldownTicks,
      };

  factory Robot.fromJson(Map<String, Object?> json) {
    return Robot(
      id: json['id'] as String,
      position: GridPoint.fromJson(
        (json['position'] as Map).cast<String, Object?>(),
      ),
      route: ((json['route'] as List?) ?? const [])
          .map(
            (item) =>
                GridPoint.fromJson((item as Map).cast<String, Object?>()),
          )
          .toList(),
      state: RobotState.values.byName(json['state'] as String),
      currentTaskId: json['currentTaskId'] as String?,
      carriedCargoId: json['carriedCargoId'] as String?,
      assignedChargerId: json['assignedChargerId'] as String?,
      battery: (json['battery'] as num).toDouble(),
      energyCapacity: (json['energyCapacity'] as num).toDouble(),
      totalTravelledDistance:
          (json['totalTravelledDistance'] as num).toDouble(),
      loadedTravelledDistance:
          (json['loadedTravelledDistance'] as num).toDouble(),
      emptyTravelledDistance:
          (json['emptyTravelledDistance'] as num).toDouble(),
      totalEnergyConsumed: (json['totalEnergyConsumed'] as num).toDouble(),
      completedTaskCount: json['completedTaskCount'] as int,
      waitingTicks: json['waitingTicks'] as int? ?? 0,
      trafficCooldownTicks: json['trafficCooldownTicks'] as int? ?? 0,
    );
  }
}

class CargoItem {
  const CargoItem({
    required this.id,
    required this.type,
    required this.workflow,
    required this.priority,
    required this.stageIndex,
    required this.status,
    required this.createdTick,
    this.currentStationId,
    this.completedTick,
  });

  final String id;
  final String type;
  final CargoWorkflow workflow;
  final CargoPriority priority;
  final int stageIndex;
  final CargoStatus status;
  final String? currentStationId;
  final int createdTick;
  final int? completedTick;

  List<StationType> get stages {
    return switch (workflow) {
      CargoWorkflow.standard => const [
          StationType.inbound,
          StationType.storage,
          StationType.packing,
          StationType.outbound,
        ],
      CargoWorkflow.urgent => const [
          StationType.inbound,
          StationType.packing,
          StationType.outbound,
        ],
      CargoWorkflow.storageOnly => const [
          StationType.inbound,
          StationType.storage,
        ],
    };
  }

  StationType? get nextStage {
    final index = stageIndex + 1;
    if (index >= stages.length) {
      return null;
    }
    return stages[index];
  }

  CargoItem copyWith({
    int? stageIndex,
    CargoStatus? status,
    Object? currentStationId = _sentinel,
    int? completedTick,
  }) {
    return CargoItem(
      id: id,
      type: type,
      workflow: workflow,
      priority: priority,
      stageIndex: stageIndex ?? this.stageIndex,
      status: status ?? this.status,
      currentStationId: identical(currentStationId, _sentinel)
          ? this.currentStationId
          : currentStationId as String?,
      createdTick: createdTick,
      completedTick: completedTick ?? this.completedTick,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'workflow': workflow.name,
        'priority': priority.name,
        'stageIndex': stageIndex,
        'status': status.name,
        'currentStationId': currentStationId,
        'createdTick': createdTick,
        'completedTick': completedTick,
      };

  factory CargoItem.fromJson(Map<String, Object?> json) {
    return CargoItem(
      id: json['id'] as String,
      type: json['type'] as String,
      workflow: CargoWorkflow.values.byName(json['workflow'] as String),
      priority: CargoPriority.values.byName(json['priority'] as String),
      stageIndex: json['stageIndex'] as int,
      status: CargoStatus.values.byName(json['status'] as String),
      currentStationId: json['currentStationId'] as String?,
      createdTick: json['createdTick'] as int,
      completedTick: json['completedTick'] as int?,
    );
  }
}

class TransportTask {
  const TransportTask({
    required this.id,
    required this.cargoId,
    required this.pickupStationId,
    required this.dropoffStationId,
    required this.pickup,
    required this.dropoff,
    required this.priority,
    required this.state,
    required this.createdTick,
    this.assignedRobotId,
    this.assignedTick,
    this.completedTick,
    this.unavailableReason,
  });

  final String id;
  final String cargoId;
  final String pickupStationId;
  final String dropoffStationId;
  final GridPoint pickup;
  final GridPoint dropoff;
  final CargoPriority priority;
  final TaskState state;
  final String? assignedRobotId;
  final int createdTick;
  final int? assignedTick;
  final int? completedTick;
  final String? unavailableReason;

  TransportTask copyWith({
    TaskState? state,
    Object? assignedRobotId = _sentinel,
    int? assignedTick,
    int? completedTick,
    Object? unavailableReason = _sentinel,
  }) {
    return TransportTask(
      id: id,
      cargoId: cargoId,
      pickupStationId: pickupStationId,
      dropoffStationId: dropoffStationId,
      pickup: pickup,
      dropoff: dropoff,
      priority: priority,
      state: state ?? this.state,
      assignedRobotId: identical(assignedRobotId, _sentinel)
          ? this.assignedRobotId
          : assignedRobotId as String?,
      createdTick: createdTick,
      assignedTick: assignedTick ?? this.assignedTick,
      completedTick: completedTick ?? this.completedTick,
      unavailableReason: identical(unavailableReason, _sentinel)
          ? this.unavailableReason
          : unavailableReason as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'cargoId': cargoId,
        'pickupStationId': pickupStationId,
        'dropoffStationId': dropoffStationId,
        'pickup': pickup.toJson(),
        'dropoff': dropoff.toJson(),
        'priority': priority.name,
        'state': state.name,
        'assignedRobotId': assignedRobotId,
        'createdTick': createdTick,
        'assignedTick': assignedTick,
        'completedTick': completedTick,
        'unavailableReason': unavailableReason,
      };

  factory TransportTask.fromJson(Map<String, Object?> json) {
    return TransportTask(
      id: json['id'] as String,
      cargoId: json['cargoId'] as String,
      pickupStationId: json['pickupStationId'] as String,
      dropoffStationId: json['dropoffStationId'] as String,
      pickup: GridPoint.fromJson(
        (json['pickup'] as Map).cast<String, Object?>(),
      ),
      dropoff: GridPoint.fromJson(
        (json['dropoff'] as Map).cast<String, Object?>(),
      ),
      priority: CargoPriority.values.byName(json['priority'] as String),
      state: TaskState.values.byName(json['state'] as String),
      assignedRobotId: json['assignedRobotId'] as String?,
      createdTick: json['createdTick'] as int,
      assignedTick: json['assignedTick'] as int?,
      completedTick: json['completedTick'] as int?,
      unavailableReason: json['unavailableReason'] as String?,
    );
  }
}

class StationRuntime {
  const StationRuntime({
    required this.stationId,
    required this.queue,
    required this.processingCargoId,
    required this.processingTicksRemaining,
    required this.congestionTicks,
  });

  final String stationId;
  final List<String> queue;
  final String? processingCargoId;
  final int processingTicksRemaining;
  final int congestionTicks;

  StationRuntime copyWith({
    List<String>? queue,
    Object? processingCargoId = _sentinel,
    int? processingTicksRemaining,
    int? congestionTicks,
  }) {
    return StationRuntime(
      stationId: stationId,
      queue: queue ?? this.queue,
      processingCargoId: identical(processingCargoId, _sentinel)
          ? this.processingCargoId
          : processingCargoId as String?,
      processingTicksRemaining:
          processingTicksRemaining ?? this.processingTicksRemaining,
      congestionTicks: congestionTicks ?? this.congestionTicks,
    );
  }

  Map<String, Object?> toJson() => {
        'stationId': stationId,
        'queue': queue,
        'processingCargoId': processingCargoId,
        'processingTicksRemaining': processingTicksRemaining,
        'congestionTicks': congestionTicks,
      };

  factory StationRuntime.fromJson(Map<String, Object?> json) {
    return StationRuntime(
      stationId: json['stationId'] as String,
      queue: ((json['queue'] as List?) ?? const []).cast<String>(),
      processingCargoId: json['processingCargoId'] as String?,
      processingTicksRemaining: json['processingTicksRemaining'] as int,
      congestionTicks: json['congestionTicks'] as int,
    );
  }
}

class SimulationEvent {
  const SimulationEvent({
    required this.tick,
    required this.type,
    required this.message,
  });

  final int tick;
  final SimulationEventType type;
  final String message;

  Map<String, Object?> toJson() => {
        'tick': tick,
        'type': type.name,
        'message': message,
      };

  factory SimulationEvent.fromJson(Map<String, Object?> json) {
    return SimulationEvent(
      tick: json['tick'] as int,
      type: SimulationEventType.values.byName(json['type'] as String),
      message: json['message'] as String,
    );
  }
}

class SimulationMetrics {
  const SimulationMetrics({
    this.completedCargoItems = 0,
    this.completedTransportTasks = 0,
    this.totalTaskWaitingTicks = 0,
    this.totalCargoCompletionTicks = 0,
    this.totalTravelledDistance = 0,
    this.loadedTravelledDistance = 0,
    this.emptyTravelledDistance = 0,
    this.totalEnergyConsumed = 0,
    this.robotIdleTicks = 0,
    this.robotMovingTicks = 0,
    this.robotChargingTicks = 0,
    this.chargerOccupiedTicks = 0,
    this.chargerQueueTicks = 0,
    this.energyRejectedTasks = 0,
    this.routeConflictCount = 0,
    this.routeReplanningCount = 0,
    this.urgentCargoCompleted = 0,
    this.urgentCargoDelayed = 0,
    this.emergencyBatteryFailures = 0,
  });

  final int completedCargoItems;
  final int completedTransportTasks;
  final int totalTaskWaitingTicks;
  final int totalCargoCompletionTicks;
  final double totalTravelledDistance;
  final double loadedTravelledDistance;
  final double emptyTravelledDistance;
  final double totalEnergyConsumed;
  final int robotIdleTicks;
  final int robotMovingTicks;
  final int robotChargingTicks;
  final int chargerOccupiedTicks;
  final int chargerQueueTicks;
  final int energyRejectedTasks;
  final int routeConflictCount;
  final int routeReplanningCount;
  final int urgentCargoCompleted;
  final int urgentCargoDelayed;
  final int emergencyBatteryFailures;

  double get averageTaskWaitingTime {
    if (completedTransportTasks == 0) {
      return 0;
    }
    return totalTaskWaitingTicks / completedTransportTasks;
  }

  double get averageCargoCompletionTime {
    if (completedCargoItems == 0) {
      return 0;
    }
    return totalCargoCompletionTicks / completedCargoItems;
  }

  double get energyPerDelivery {
    if (completedCargoItems == 0) {
      return 0;
    }
    return totalEnergyConsumed / completedCargoItems;
  }

  double utilisationFor(int robotCount, int tick) {
    final total = robotCount * max(tick, 1);
    return robotMovingTicks / total;
  }

  SimulationMetrics copyWith({
    int? completedCargoItems,
    int? completedTransportTasks,
    int? totalTaskWaitingTicks,
    int? totalCargoCompletionTicks,
    double? totalTravelledDistance,
    double? loadedTravelledDistance,
    double? emptyTravelledDistance,
    double? totalEnergyConsumed,
    int? robotIdleTicks,
    int? robotMovingTicks,
    int? robotChargingTicks,
    int? chargerOccupiedTicks,
    int? chargerQueueTicks,
    int? energyRejectedTasks,
    int? routeConflictCount,
    int? routeReplanningCount,
    int? urgentCargoCompleted,
    int? urgentCargoDelayed,
    int? emergencyBatteryFailures,
  }) {
    return SimulationMetrics(
      completedCargoItems: completedCargoItems ?? this.completedCargoItems,
      completedTransportTasks:
          completedTransportTasks ?? this.completedTransportTasks,
      totalTaskWaitingTicks:
          totalTaskWaitingTicks ?? this.totalTaskWaitingTicks,
      totalCargoCompletionTicks:
          totalCargoCompletionTicks ?? this.totalCargoCompletionTicks,
      totalTravelledDistance:
          totalTravelledDistance ?? this.totalTravelledDistance,
      loadedTravelledDistance:
          loadedTravelledDistance ?? this.loadedTravelledDistance,
      emptyTravelledDistance:
          emptyTravelledDistance ?? this.emptyTravelledDistance,
      totalEnergyConsumed: totalEnergyConsumed ?? this.totalEnergyConsumed,
      robotIdleTicks: robotIdleTicks ?? this.robotIdleTicks,
      robotMovingTicks: robotMovingTicks ?? this.robotMovingTicks,
      robotChargingTicks: robotChargingTicks ?? this.robotChargingTicks,
      chargerOccupiedTicks: chargerOccupiedTicks ?? this.chargerOccupiedTicks,
      chargerQueueTicks: chargerQueueTicks ?? this.chargerQueueTicks,
      energyRejectedTasks: energyRejectedTasks ?? this.energyRejectedTasks,
      routeConflictCount: routeConflictCount ?? this.routeConflictCount,
      routeReplanningCount:
          routeReplanningCount ?? this.routeReplanningCount,
      urgentCargoCompleted:
          urgentCargoCompleted ?? this.urgentCargoCompleted,
      urgentCargoDelayed: urgentCargoDelayed ?? this.urgentCargoDelayed,
      emergencyBatteryFailures:
          emergencyBatteryFailures ?? this.emergencyBatteryFailures,
    );
  }

  Map<String, Object?> toJson() => {
        'completedCargoItems': completedCargoItems,
        'completedTransportTasks': completedTransportTasks,
        'totalTaskWaitingTicks': totalTaskWaitingTicks,
        'totalCargoCompletionTicks': totalCargoCompletionTicks,
        'totalTravelledDistance': totalTravelledDistance,
        'loadedTravelledDistance': loadedTravelledDistance,
        'emptyTravelledDistance': emptyTravelledDistance,
        'totalEnergyConsumed': totalEnergyConsumed,
        'robotIdleTicks': robotIdleTicks,
        'robotMovingTicks': robotMovingTicks,
        'robotChargingTicks': robotChargingTicks,
        'chargerOccupiedTicks': chargerOccupiedTicks,
        'chargerQueueTicks': chargerQueueTicks,
        'energyRejectedTasks': energyRejectedTasks,
        'routeConflictCount': routeConflictCount,
        'routeReplanningCount': routeReplanningCount,
        'urgentCargoCompleted': urgentCargoCompleted,
        'urgentCargoDelayed': urgentCargoDelayed,
        'emergencyBatteryFailures': emergencyBatteryFailures,
      };

  factory SimulationMetrics.fromJson(Map<String, Object?> json) {
    return SimulationMetrics(
      completedCargoItems: json['completedCargoItems'] as int? ?? 0,
      completedTransportTasks: json['completedTransportTasks'] as int? ?? 0,
      totalTaskWaitingTicks: json['totalTaskWaitingTicks'] as int? ?? 0,
      totalCargoCompletionTicks:
          json['totalCargoCompletionTicks'] as int? ?? 0,
      totalTravelledDistance:
          (json['totalTravelledDistance'] as num?)?.toDouble() ?? 0,
      loadedTravelledDistance:
          (json['loadedTravelledDistance'] as num?)?.toDouble() ?? 0,
      emptyTravelledDistance:
          (json['emptyTravelledDistance'] as num?)?.toDouble() ?? 0,
      totalEnergyConsumed:
          (json['totalEnergyConsumed'] as num?)?.toDouble() ?? 0,
      robotIdleTicks: json['robotIdleTicks'] as int? ?? 0,
      robotMovingTicks: json['robotMovingTicks'] as int? ?? 0,
      robotChargingTicks: json['robotChargingTicks'] as int? ?? 0,
      chargerOccupiedTicks: json['chargerOccupiedTicks'] as int? ?? 0,
      chargerQueueTicks: json['chargerQueueTicks'] as int? ?? 0,
      energyRejectedTasks: json['energyRejectedTasks'] as int? ?? 0,
      routeConflictCount: json['routeConflictCount'] as int? ?? 0,
      routeReplanningCount: json['routeReplanningCount'] as int? ?? 0,
      urgentCargoCompleted: json['urgentCargoCompleted'] as int? ?? 0,
      urgentCargoDelayed: json['urgentCargoDelayed'] as int? ?? 0,
      emergencyBatteryFailures:
          json['emergencyBatteryFailures'] as int? ?? 0,
    );
  }
}

class WarehouseScenario {
  const WarehouseScenario({
    required this.config,
    required this.layout,
    required this.robots,
  });

  final ScenarioConfig config;
  final WarehouseLayout layout;
  final List<Robot> robots;

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'config': config.toJson(),
        'layout': layout.toJson(),
        'robots': robots.map((robot) => robot.toJson()).toList(),
      };

  String toPrettyJson() {
    return const JsonEncoder.withIndent('  ').convert(toJson());
  }

  factory WarehouseScenario.fromJson(Map<String, Object?> json) {
    return WarehouseScenario(
      config: ScenarioConfig.fromJson(
        (json['config'] as Map).cast<String, Object?>(),
      ),
      layout: WarehouseLayout.fromJson(
        (json['layout'] as Map).cast<String, Object?>(),
      ),
      robots: ((json['robots'] as List?) ?? const [])
          .map(
            (item) => Robot.fromJson((item as Map).cast<String, Object?>()),
          )
          .toList(),
    );
  }
}

class SimulationState {
  const SimulationState({
    required this.scenario,
    required this.tick,
    required this.robots,
    required this.cargo,
    required this.tasks,
    required this.stationStates,
    required this.events,
    required this.metrics,
    required this.reservations,
    required this.isRunning,
    this.selectedRobotId,
    this.showRoutes = true,
    this.showReservations = false,
    this.showBattery = true,
    this.showStationQueues = true,
  });

  final WarehouseScenario scenario;
  final int tick;
  final List<Robot> robots;
  final List<CargoItem> cargo;
  final List<TransportTask> tasks;
  final Map<String, StationRuntime> stationStates;
  final List<SimulationEvent> events;
  final SimulationMetrics metrics;
  final Map<GridPoint, String> reservations;
  final bool isRunning;
  final String? selectedRobotId;
  final bool showRoutes;
  final bool showReservations;
  final bool showBattery;
  final bool showStationQueues;

  Robot? get selectedRobot {
    if (selectedRobotId == null) {
      return null;
    }
    for (final robot in robots) {
      if (robot.id == selectedRobotId) {
        return robot;
      }
    }
    return null;
  }

  SimulationState copyWith({
    int? tick,
    List<Robot>? robots,
    List<CargoItem>? cargo,
    List<TransportTask>? tasks,
    Map<String, StationRuntime>? stationStates,
    List<SimulationEvent>? events,
    SimulationMetrics? metrics,
    Map<GridPoint, String>? reservations,
    bool? isRunning,
    Object? selectedRobotId = _sentinel,
    bool? showRoutes,
    bool? showReservations,
    bool? showBattery,
    bool? showStationQueues,
  }) {
    return SimulationState(
      scenario: scenario,
      tick: tick ?? this.tick,
      robots: robots ?? this.robots,
      cargo: cargo ?? this.cargo,
      tasks: tasks ?? this.tasks,
      stationStates: stationStates ?? this.stationStates,
      events: events ?? this.events,
      metrics: metrics ?? this.metrics,
      reservations: reservations ?? this.reservations,
      isRunning: isRunning ?? this.isRunning,
      selectedRobotId: identical(selectedRobotId, _sentinel)
          ? this.selectedRobotId
          : selectedRobotId as String?,
      showRoutes: showRoutes ?? this.showRoutes,
      showReservations: showReservations ?? this.showReservations,
      showBattery: showBattery ?? this.showBattery,
      showStationQueues: showStationQueues ?? this.showStationQueues,
    );
  }
}

class SavedRun {
  const SavedRun({
    required this.id,
    required this.scenarioName,
    required this.seed,
    required this.finishedAt,
    required this.durationTicks,
    required this.robotCount,
    required this.chargerCount,
    required this.metrics,
  });

  final String id;
  final String scenarioName;
  final int seed;
  final DateTime finishedAt;
  final int durationTicks;
  final int robotCount;
  final int chargerCount;
  final SimulationMetrics metrics;

  Map<String, Object?> toJson() => {
        'id': id,
        'scenarioName': scenarioName,
        'seed': seed,
        'finishedAt': finishedAt.toIso8601String(),
        'durationTicks': durationTicks,
        'robotCount': robotCount,
        'chargerCount': chargerCount,
        'metrics': metrics.toJson(),
      };

  factory SavedRun.fromJson(Map<String, Object?> json) {
    return SavedRun(
      id: json['id'] as String,
      scenarioName: json['scenarioName'] as String,
      seed: json['seed'] as int,
      finishedAt: DateTime.parse(json['finishedAt'] as String),
      durationTicks: json['durationTicks'] as int,
      robotCount: json['robotCount'] as int,
      chargerCount: json['chargerCount'] as int,
      metrics: SimulationMetrics.fromJson(
        (json['metrics'] as Map).cast<String, Object?>(),
      ),
    );
  }
}

const Object _sentinel = Object();
