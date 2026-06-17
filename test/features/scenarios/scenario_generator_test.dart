import 'package:flutter_test/flutter_test.dart';
import 'package:robo_route/features/pathfinding/pathfinder.dart';
import 'package:robo_route/features/scenarios/scenario_generator.dart';
import 'package:robo_route/features/scenarios/scenario_models.dart';
import 'package:robo_route/features/simulation/simulation_engine.dart';

void main() {
  test('same seed and config generate the same layout', () {
    final generator = ScenarioGenerator();
    final config = ScenarioConfig.defaults();

    final first = generator.generate(config);
    final second = generator.generate(config);

    expect(first.toPrettyJson(), second.toPrettyJson());
  });

  test('generator keeps dock doors on edges and spreads robot bases', () {
    final scenario = ScenarioGenerator().generate(
      ScenarioConfig.defaults().copyWith(
        seed: 7001,
        robotCount: 6,
        chargerCount: 4,
        shelfDensity: 0,
        dynamicEventsEnabled: false,
      ),
    );
    final layout = scenario.layout;
    final inbound = layout.stations
        .firstWhere((station) => station.type == StationType.inbound);
    final outbound = layout.stations
        .firstWhere((station) => station.type == StationType.outbound);
    final chargers = layout.stations
        .where((station) => station.type == StationType.charging)
        .map((station) => station.position)
        .toList();
    final bases = scenario.robots.map((robot) => robot.position).toList();

    String stagingLane(GridPoint point) {
      if (point.y == 1) {
        return 'top';
      }
      if (point.y == layout.height - 2) {
        return 'bottom';
      }
      if (point.x == 2) {
        return 'left';
      }
      if (point.x == layout.width - 3) {
        return 'right';
      }
      return 'inner';
    }

    expect(inbound.position.x, 1);
    expect(outbound.position.x, layout.width - 2);
    expect(chargers.toSet().length, 4);
    expect(
      chargers.every(
        (point) =>
            point.x == 1 ||
            point.x == layout.width - 2 ||
            point.y == 1 ||
            point.y == layout.height - 2,
      ),
      isTrue,
    );
    expect(bases.toSet().length, 6);
    expect(bases.map(stagingLane).toSet().length, greaterThan(1));
  });

  test('standard cargo is stored on a shelf before packing', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 5,
      height: 3,
      robotCount: 1,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    const shelfSlot = ShelfStorageSlot(
      id: 'shelf-2-1',
      shelfPosition: GridPoint(2, 1),
      accessPoint: GridPoint(1, 1),
      capacity: 4,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: WarehouseLayout(
        width: 5,
        height: 3,
        shelves: {const GridPoint(2, 1)},
        temporaryObstacles: const {},
        stations: const [
          WarehouseStation(
            id: 'packing-1',
            type: StationType.packing,
            position: GridPoint(3, 1),
            capacity: 3,
            processingTicks: 3,
          ),
          WarehouseStation(
            id: 'outbound-1',
            type: StationType.outbound,
            position: GridPoint(4, 1),
            capacity: 5,
            processingTicks: 2,
          ),
        ],
        parkingPoints: const [],
        shelfStorageSlots: const [shelfSlot],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(1, 1),
          route: [],
          state: RobotState.movingToDestination,
          currentTaskId: 'T-shelf',
          carriedCargoId: 'C-shelf',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const cargo = CargoItem(
      id: 'C-shelf',
      type: 'Tote',
      workflow: CargoWorkflow.standard,
      priority: CargoPriority.standard,
      stageIndex: 0,
      status: CargoStatus.inTransport,
      currentStationId: null,
      createdTick: 0,
    );
    const task = TransportTask(
      id: 'T-shelf',
      cargoId: 'C-shelf',
      pickupStationId: 'inbound-1',
      dropoffStationId: 'shelf-2-1',
      pickup: GridPoint(0, 1),
      dropoff: GridPoint(1, 1),
      priority: CargoPriority.standard,
      state: TaskState.cargoInTransport,
      assignedRobotId: 'R-01',
      createdTick: 0,
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [cargo],
      tasks: const [task],
      stationStates: const {
        'packing-1': StationRuntime(
          stationId: 'packing-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
        'outbound-1': StationRuntime(
          stationId: 'outbound-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final storedCargo = next.cargo.single;
    final shelfToPacking =
        next.tasks.firstWhere((item) => item.id != 'T-shelf');

    expect(storedCargo.stageIndex, 1);
    expect(storedCargo.status, CargoStatus.waiting);
    expect(storedCargo.currentStationId, shelfSlot.id);
    expect(shelfToPacking.pickupStationId, shelfSlot.id);
    expect(shelfToPacking.pickup, shelfSlot.accessPoint);
    expect(shelfToPacking.dropoffStationId, 'packing-1');
    expect(next.robots.single.carriedCargoId, isNull);
  });

  test('pathfinder prevents diagonal corner cutting', () {
    final layout = WarehouseLayout(
      width: 3,
      height: 3,
      shelves: {const GridPoint(1, 0), const GridPoint(0, 1)},
      temporaryObstacles: const {},
      stations: const [],
      parkingPoints: const [],
    );

    final result = const Pathfinder().findPath(
      layout: layout,
      start: const GridPoint(0, 0),
      goal: const GridPoint(1, 1),
      allowDiagonal: true,
    );

    expect(result.found, isFalse);
  });

  test('simulation advances ticks deterministically', () {
    final scenario = ScenarioGenerator().generate(ScenarioConfig.defaults());
    final engine = SimulationEngine();
    final initial = engine.initialState(scenario);

    final next = engine.advance(initial);

    expect(next.tick, 1);
    expect(next.scenario.config.seed, initial.scenario.config.seed);
  });

  test('blocked robot replans around another robot cell', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 5,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 5,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [],
    );
    const task = TransportTask(
      id: 'T-traffic',
      cargoId: 'C-traffic',
      pickupStationId: 'inbound-1',
      dropoffStationId: 'outbound-1',
      pickup: GridPoint(4, 1),
      dropoff: GridPoint(4, 1),
      priority: CargoPriority.standard,
      state: TaskState.assigned,
      assignedRobotId: 'R-01',
      createdTick: 0,
    );
    const robots = [
      Robot(
        id: 'R-01',
        position: GridPoint(0, 1),
        route: [GridPoint(1, 1), GridPoint(2, 1), GridPoint(3, 1)],
        state: RobotState.movingToPickup,
        currentTaskId: 'T-traffic',
        battery: 100,
        energyCapacity: 100,
        totalTravelledDistance: 0,
        loadedTravelledDistance: 0,
        emptyTravelledDistance: 0,
        totalEnergyConsumed: 0,
        completedTaskCount: 0,
      ),
      Robot(
        id: 'R-02',
        position: GridPoint(1, 1),
        route: [],
        state: RobotState.idle,
        battery: 100,
        energyCapacity: 100,
        totalTravelledDistance: 0,
        loadedTravelledDistance: 0,
        emptyTravelledDistance: 0,
        totalEnergyConsumed: 0,
        completedTaskCount: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: robots,
      cargo: const [],
      tasks: const [task],
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final reroutedRobot =
        next.robots.firstWhere((robot) => robot.id == 'R-01');

    expect(reroutedRobot.position, isNot(const GridPoint(1, 1)));
    expect(
      reroutedRobot.route.isEmpty ? null : reroutedRobot.route.first,
      isNot(const GridPoint(1, 1)),
    );
    expect(next.robots.map((robot) => robot.position).toSet().length, 2);
  });

  test('reservation conflict makes lower priority robot wait', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 4,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 4,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 1),
          route: [GridPoint(1, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-01',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-02',
          position: GridPoint(2, 1),
          route: [GridPoint(1, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-02',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-01',
        cargoId: 'C-01',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(1, 1),
        dropoff: GridPoint(1, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-01',
        createdTick: 0,
      ),
      TransportTask(
        id: 'T-02',
        cargoId: 'C-02',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(1, 1),
        dropoff: GridPoint(1, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-02',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final first = next.robots.firstWhere((robot) => robot.id == 'R-01');
    final second = next.robots.firstWhere((robot) => robot.id == 'R-02');

    expect(first.position, const GridPoint(1, 1));
    expect(second.position, const GridPoint(2, 1));
    expect(second.state, RobotState.waitingForPath);
    expect(second.waitingTicks, 1);
    expect(next.reservations[const GridPoint(1, 1)], 'R-01');
    expect(next.reservations[const GridPoint(2, 1)], 'R-02');
    expect(next.robots.map((robot) => robot.position).toSet().length, 2);
  });

  test('reservation table prevents direct cell swaps', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 3,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 3,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 1),
          route: [GridPoint(1, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-01',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-02',
          position: GridPoint(1, 1),
          route: [GridPoint(0, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-02',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-01',
        cargoId: 'C-01',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(1, 1),
        dropoff: GridPoint(2, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-01',
        createdTick: 0,
      ),
      TransportTask(
        id: 'T-02',
        cargoId: 'C-02',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(0, 1),
        dropoff: GridPoint(2, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-02',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final first = next.robots.firstWhere((robot) => robot.id == 'R-01');
    final second = next.robots.firstWhere((robot) => robot.id == 'R-02');

    expect(first.position, const GridPoint(0, 1));
    expect(second.position, const GridPoint(1, 1));
    expect(first.waitingTicks, 1);
    expect(second.waitingTicks, 1);
    expect(next.robots.map((robot) => robot.position).toSet().length, 2);
  });

  test('traffic cooldown robot does not reserve its planned next cell', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 4,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 4,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(1, 0),
          route: [GridPoint(1, 1)],
          state: RobotState.waitingForPath,
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
          trafficCooldownTicks: 2,
        ),
        Robot(
          id: 'R-02',
          position: GridPoint(0, 1),
          route: [GridPoint(1, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-02',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-02',
        cargoId: 'C-02',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(2, 1),
        dropoff: GridPoint(3, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-02',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final paused = next.robots.firstWhere((robot) => robot.id == 'R-01');
    final mover = next.robots.firstWhere((robot) => robot.id == 'R-02');

    expect(paused.position, const GridPoint(1, 0));
    expect(paused.trafficCooldownTicks, 1);
    expect(mover.position, const GridPoint(1, 1));
    expect(next.reservations[const GridPoint(1, 1)], 'R-02');
  });

  test('passive robot yields when it blocks an active route', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 4,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 4,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(1, 1),
          route: [],
          state: RobotState.idle,
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-04',
          position: GridPoint(2, 1),
          route: [GridPoint(1, 1), GridPoint(0, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-04',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-04',
        cargoId: 'C-04',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(0, 1),
        dropoff: GridPoint(3, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-04',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final blocker = next.robots.firstWhere((robot) => robot.id == 'R-01');
    final mover = next.robots.firstWhere((robot) => robot.id == 'R-04');

    expect(blocker.position, isNot(const GridPoint(1, 1)));
    expect(mover.position, const GridPoint(1, 1));
    expect(next.robots.map((robot) => robot.position).toSet().length, 2);
  });

  test('waiting robot takes safe detour around a held cell', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 5,
      height: 3,
      robotCount: 2,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 5,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(2, 1),
          route: [],
          state: RobotState.emergencyStop,
          battery: 0,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-04',
          position: GridPoint(1, 1),
          route: [GridPoint(2, 1), GridPoint(3, 1)],
          state: RobotState.waitingForPath,
          currentTaskId: 'T-04',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
          waitingTicks: 2,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-04',
        cargoId: 'C-04',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(3, 1),
        dropoff: GridPoint(4, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-04',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final mover = next.robots.firstWhere((robot) => robot.id == 'R-04');

    expect(mover.position, isNot(const GridPoint(1, 1)));
    expect(mover.position, isNot(const GridPoint(2, 1)));
    expect(next.robots.map((robot) => robot.position).toSet().length, 2);
  });

  test('line jam advances front to back through reservations', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 7,
      height: 3,
      robotCount: 3,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 7,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(3, 1),
          route: [GridPoint(4, 1), GridPoint(5, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-01',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-02',
          position: GridPoint(2, 1),
          route: [GridPoint(3, 1), GridPoint(4, 1), GridPoint(5, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-02',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
        Robot(
          id: 'R-03',
          position: GridPoint(1, 1),
          route: [GridPoint(2, 1), GridPoint(3, 1), GridPoint(4, 1)],
          state: RobotState.movingToPickup,
          currentTaskId: 'T-03',
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const tasks = [
      TransportTask(
        id: 'T-01',
        cargoId: 'C-01',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(5, 1),
        dropoff: GridPoint(6, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-01',
        createdTick: 0,
      ),
      TransportTask(
        id: 'T-02',
        cargoId: 'C-02',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(5, 1),
        dropoff: GridPoint(6, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-02',
        createdTick: 0,
      ),
      TransportTask(
        id: 'T-03',
        cargoId: 'C-03',
        pickupStationId: 'inbound-1',
        dropoffStationId: 'outbound-1',
        pickup: GridPoint(5, 1),
        dropoff: GridPoint(6, 1),
        priority: CargoPriority.standard,
        state: TaskState.assigned,
        assignedRobotId: 'R-03',
        createdTick: 0,
      ),
    ];
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: tasks,
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final front = next.robots.firstWhere((robot) => robot.id == 'R-01');
    final middle = next.robots.firstWhere((robot) => robot.id == 'R-02');
    final back = next.robots.firstWhere((robot) => robot.id == 'R-03');

    expect(front.position, const GridPoint(4, 1));
    expect(middle.position, const GridPoint(3, 1));
    expect(back.position, const GridPoint(2, 1));
    expect(next.robots.map((robot) => robot.position).toSet().length, 3);
  });

  test('idle robot returns to its parking base when no tasks are waiting', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 5,
      height: 3,
      robotCount: 1,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 5,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [GridPoint(0, 1)],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(4, 1),
          route: [],
          state: RobotState.idle,
          battery: 100,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: const [],
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;

    expect(robot.state, RobotState.returningToBase);
    expect(robot.position, const GridPoint(3, 1));
    expect(robot.route.last, const GridPoint(0, 1));
  });

  test('free robot tops up at charger dock before returning to base', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 5,
      height: 4,
      robotCount: 1,
      initialCargoCount: 0,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 5,
        height: 4,
        shelves: {},
        temporaryObstacles: {},
        stations: [
          WarehouseStation(
            id: 'charger-1',
            type: StationType.charging,
            position: GridPoint(2, 2),
            capacity: 1,
            processingTicks: 0,
          ),
        ],
        parkingPoints: [GridPoint(0, 1)],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 1),
          route: [],
          state: RobotState.idle,
          battery: 60,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: const [],
      stationStates: const {
        'charger-1': StationRuntime(
          stationId: 'charger-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;

    expect(robot.state, RobotState.movingToCharger);
    expect(robot.assignedChargerId, 'charger-1');
    expect(robot.position, const GridPoint(1, 1));
    expect(robot.route.last, const GridPoint(2, 1));
    expect(robot.route, isNot(contains(const GridPoint(2, 2))));
  });

  test('task generator refills cargo before the next scheduled interval', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 6,
      height: 3,
      robotCount: 4,
      initialCargoCount: 0,
      cargoArrivalInterval: 100,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 6,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [
          WarehouseStation(
            id: 'inbound-1',
            type: StationType.inbound,
            position: GridPoint(0, 1),
            capacity: 4,
            processingTicks: 3,
          ),
          WarehouseStation(
            id: 'storage-1',
            type: StationType.storage,
            position: GridPoint(3, 1),
            capacity: 4,
            processingTicks: 3,
          ),
          WarehouseStation(
            id: 'packing-1',
            type: StationType.packing,
            position: GridPoint(4, 1),
            capacity: 4,
            processingTicks: 3,
          ),
          WarehouseStation(
            id: 'outbound-1',
            type: StationType.outbound,
            position: GridPoint(5, 1),
            capacity: 4,
            processingTicks: 3,
          ),
        ],
        parkingPoints: [],
      ),
      robots: const [],
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: const [],
      cargo: const [],
      tasks: const [],
      stationStates: const {
        'inbound-1': StationRuntime(
          stationId: 'inbound-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
        'storage-1': StationRuntime(
          stationId: 'storage-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
        'packing-1': StationRuntime(
          stationId: 'packing-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
        'outbound-1': StationRuntime(
          stationId: 'outbound-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final inbound = next.stationStates['inbound-1']!;

    expect(next.cargo.length, 2);
    expect(next.tasks.length, 2);
    expect(inbound.processingCargoId, isNull);
    expect(inbound.queue, isEmpty);
    expect(
      next.events.map((event) => event.message),
      anyElement(contains('Task generator released')),
    );
  });

  test('robot cannot move when battery cannot pay next cell cost', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 3,
      height: 1,
      robotCount: 1,
      initialCargoCount: 0,
      cargoArrivalInterval: 100,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 3,
        height: 1,
        shelves: {},
        temporaryObstacles: {},
        stations: [],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 0),
          route: [GridPoint(1, 0)],
          state: RobotState.movingToPickup,
          battery: 0.2,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: const [],
      stationStates: const {},
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;

    expect(robot.position, const GridPoint(0, 0));
    expect(robot.state, RobotState.emergencyStop);
    expect(next.metrics.emergencyBatteryFailures, 1);
  });

  test('robot routes to charger immediately after delivery when reserve is low', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 6,
      height: 3,
      robotCount: 1,
      initialCargoCount: 0,
      cargoArrivalInterval: 100,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 6,
        height: 3,
        shelves: {},
        temporaryObstacles: {},
        stations: [
          WarehouseStation(
            id: 'outbound-1',
            type: StationType.outbound,
            position: GridPoint(1, 1),
            capacity: 4,
            processingTicks: 1,
          ),
          WarehouseStation(
            id: 'charger-1',
            type: StationType.charging,
            position: GridPoint(4, 1),
            capacity: 1,
            processingTicks: 0,
          ),
        ],
        parkingPoints: [GridPoint(0, 0)],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(1, 1),
          route: [],
          state: RobotState.movingToDestination,
          currentTaskId: 'T-deliver',
          carriedCargoId: 'C-deliver',
          battery: 20,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const task = TransportTask(
      id: 'T-deliver',
      cargoId: 'C-deliver',
      pickupStationId: 'storage-1',
      dropoffStationId: 'outbound-1',
      pickup: GridPoint(0, 1),
      dropoff: GridPoint(1, 1),
      priority: CargoPriority.standard,
      state: TaskState.cargoInTransport,
      assignedRobotId: 'R-01',
      createdTick: 0,
    );
    const cargo = CargoItem(
      id: 'C-deliver',
      type: 'Carton',
      workflow: CargoWorkflow.storageOnly,
      priority: CargoPriority.standard,
      stageIndex: 0,
      status: CargoStatus.inTransport,
      createdTick: 0,
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [cargo],
      tasks: const [task],
      stationStates: const {
        'outbound-1': StationRuntime(
          stationId: 'outbound-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
        'charger-1': StationRuntime(
          stationId: 'charger-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;

    expect(robot.currentTaskId, isNull);
    expect(robot.carriedCargoId, isNull);
    expect(robot.state, RobotState.movingToCharger);
    expect(robot.assignedChargerId, 'charger-1');
    expect(robot.route.last, const GridPoint(4, 0));
  });

  test('robot starts charging after reaching charger with exact battery', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 3,
      height: 1,
      robotCount: 1,
      initialCargoCount: 0,
      cargoArrivalInterval: 100,
      diagonalMovement: false,
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 3,
        height: 1,
        shelves: {},
        temporaryObstacles: {},
        stations: [
          WarehouseStation(
            id: 'charger-1',
            type: StationType.charging,
            position: GridPoint(2, 0),
            capacity: 1,
            processingTicks: 0,
          ),
        ],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 0),
          route: [GridPoint(1, 0)],
          state: RobotState.movingToCharger,
          assignedChargerId: 'charger-1',
          battery: 0.85,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: const [],
      stationStates: const {
        'charger-1': StationRuntime(
          stationId: 'charger-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;

    expect(robot.position, const GridPoint(1, 0));
    expect(robot.battery, 0);
    expect(robot.state, RobotState.charging);
    expect(next.metrics.emergencyBatteryFailures, 0);
  });

  test('robot charges first when a task would break charger reserve', () {
    final config = ScenarioConfig.defaults().copyWith(
      width: 20,
      height: 1,
      robotCount: 1,
      initialCargoCount: 0,
      cargoArrivalInterval: 100,
      diagonalMovement: false,
      energy: const EnergyConfig(
        initialBatteryMin: 28,
        initialBatteryMax: 28,
        lowBatteryThreshold: 10,
        opportunisticChargeThreshold: 20,
      ),
    );
    final scenario = WarehouseScenario(
      config: config,
      layout: const WarehouseLayout(
        width: 20,
        height: 1,
        shelves: {},
        temporaryObstacles: {},
        stations: [
          WarehouseStation(
            id: 'charger-1',
            type: StationType.charging,
            position: GridPoint(19, 0),
            capacity: 1,
            processingTicks: 0,
          ),
        ],
        parkingPoints: [],
      ),
      robots: const [
        Robot(
          id: 'R-01',
          position: GridPoint(0, 0),
          route: [],
          state: RobotState.idle,
          battery: 28,
          energyCapacity: 100,
          totalTravelledDistance: 0,
          loadedTravelledDistance: 0,
          emptyTravelledDistance: 0,
          totalEnergyConsumed: 0,
          completedTaskCount: 0,
        ),
      ],
    );
    const task = TransportTask(
      id: 'T-reserve',
      cargoId: 'C-reserve',
      pickupStationId: 'inbound-1',
      dropoffStationId: 'outbound-1',
      pickup: GridPoint(1, 0),
      dropoff: GridPoint(14, 0),
      priority: CargoPriority.standard,
      state: TaskState.waiting,
      createdTick: 0,
    );
    final state = SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: const [],
      tasks: const [task],
      stationStates: const {
        'charger-1': StationRuntime(
          stationId: 'charger-1',
          queue: [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
      },
      events: const [],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: true,
    );

    final next = SimulationEngine().advance(state);
    final robot = next.robots.single;
    final waitingTask = next.tasks.single;

    expect(robot.currentTaskId, isNull);
    expect(robot.state, RobotState.movingToCharger);
    expect(robot.assignedChargerId, 'charger-1');
    expect(robot.position, const GridPoint(1, 0));
    expect(waitingTask.state, TaskState.waiting);
    expect(
      waitingTask.unavailableReason,
      'Needs charge reserve before assignment',
    );
  });
}
