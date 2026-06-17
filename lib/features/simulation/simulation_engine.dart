import 'dart:math';

import '../pathfinding/pathfinder.dart';
import '../scenarios/scenario_models.dart';
import '../scenarios/seeded_random.dart';

class SimulationEngine {
  SimulationEngine({Pathfinder? pathfinder})
      : _pathfinder = pathfinder ?? const Pathfinder();

  static const _trafficEnergyReserveMultiplier = 1.10;

  final Pathfinder _pathfinder;

  SimulationState initialState(WarehouseScenario scenario) {
    final stationStates = <String, StationRuntime>{
      for (final station in scenario.layout.stations)
        station.id: StationRuntime(
          stationId: station.id,
          queue: const [],
          processingCargoId: null,
          processingTicksRemaining: 0,
          congestionTicks: 0,
        ),
    };

    final cargo = <CargoItem>[];
    final tasks = <TransportTask>[];
    final inboundStations = scenario.layout.stationsOfType(StationType.inbound);
    if (inboundStations.isNotEmpty) {
      final inbound = inboundStations.first;
      for (var i = 0; i < scenario.config.initialCargoCount; i++) {
        final item = _createCargo(
          tick: 0,
          index: i,
          config: scenario.config,
          random: SeededRandom(scenario.config.seed + i * 41),
        ).copyWith(
          status: CargoStatus.waiting,
          currentStationId: inbound.id,
        );
        cargo.add(item);
        final task = _createTransportTaskForCargo(
          layout: scenario.layout,
          item: item,
          pickup: inbound,
          tick: 0,
          sequence: tasks.length + 1,
          cargo: cargo,
          tasks: tasks,
          allowDiagonal: scenario.config.diagonalMovement,
        );
        if (task != null) {
          tasks.add(task);
        } else {
          final runtime = stationStates[inbound.id]!;
          stationStates[inbound.id] = runtime.copyWith(
            queue: [...runtime.queue, item.id],
          );
        }
      }
    }

    return SimulationState(
      scenario: scenario,
      tick: 0,
      robots: scenario.robots,
      cargo: cargo,
      tasks: tasks,
      stationStates: stationStates,
      events: const [
        SimulationEvent(
          tick: 0,
          type: SimulationEventType.cargoCreated,
          message: 'Scenario generated and ready.',
        ),
      ],
      metrics: const SimulationMetrics(),
      reservations: const {},
      isRunning: false,
    );
  }

  SimulationState advance(SimulationState state) {
    if (state.tick >= state.scenario.config.simulationDuration) {
      return state.copyWith(isRunning: false);
    }

    final tick = state.tick + 1;
    var robots = state.robots.map((robot) => robot).toList();
    var cargo = state.cargo.map((item) => item).toList();
    var tasks = state.tasks.map((task) => task).toList();
    final stationStates = <String, StationRuntime>{...state.stationStates};
    final events = <SimulationEvent>[...state.events];
    var metrics = state.metrics;
    final random = SeededRandom(state.scenario.config.seed + tick * 7919);

    final arrivals = _createDynamicCargo(
      state: state,
      tick: tick,
      random: random,
    );
    cargo = [...cargo, ...arrivals.items];
    tasks = [...tasks, ...arrivals.tasks];
    events.addAll(arrivals.events);
    for (final queueEntry in arrivals.stationQueues.entries) {
      final runtime = stationStates[queueEntry.key]!;
      stationStates[queueEntry.key] = runtime.copyWith(
        queue: [...runtime.queue, ...queueEntry.value],
      );
    }

    final stationResult = _processStations(
      state: state,
      tick: tick,
      cargo: cargo,
      tasks: tasks,
      stationStates: stationStates,
    );
    cargo = stationResult.cargo;
    tasks = stationResult.tasks;
    metrics = _mergeMetrics(metrics, stationResult.metricsDelta);
    events.addAll(stationResult.events);

    final dispatchResult = _dispatchTasks(
      state: state,
      tick: tick,
      robots: robots,
      tasks: tasks,
      cargo: cargo,
      metrics: metrics,
    );
    robots = dispatchResult.robots;
    tasks = dispatchResult.tasks;
    metrics = dispatchResult.metrics;
    events.addAll(dispatchResult.events);

    final routeResult = _ensureRoutes(
      state: state,
      tick: tick,
      robots: robots,
      tasks: tasks,
    );
    robots = routeResult.robots;
    metrics = _mergeMetrics(metrics, routeResult.metricsDelta);
    events.addAll(routeResult.events);

    final movementResult = _moveRobots(
      state: state,
      tick: tick,
      robots: robots,
      tasks: tasks,
      cargo: cargo,
      stationStates: stationStates,
      metrics: metrics,
    );
    robots = movementResult.robots;
    tasks = movementResult.tasks;
    cargo = movementResult.cargo;
    metrics = movementResult.metrics;
    events.addAll(movementResult.events);

    final cappedEvents = events.length > 160
        ? events.sublist(events.length - 160)
        : events;

    return state.copyWith(
      tick: tick,
      robots: robots,
      cargo: cargo,
      tasks: tasks,
      stationStates: stationStates,
      events: cappedEvents,
      metrics: metrics,
      reservations: movementResult.reservations,
      isRunning: state.isRunning &&
          tick < state.scenario.config.simulationDuration,
    );
  }

  _CargoArrivalResult _createDynamicCargo({
    required SimulationState state,
    required int tick,
    required SeededRandom random,
  }) {
    final config = state.scenario.config;
    final inbound = state.scenario.layout.stationsOfType(StationType.inbound);
    if (inbound.isEmpty) {
      return _CargoArrivalResult.empty();
    }

    final activeCargo = state.cargo
        .where(
          (item) =>
              item.status != CargoStatus.completed &&
              item.status != CargoStatus.failed,
        )
        .length;
    final interval = max(1, config.cargoArrivalInterval);
    final scheduledArrival = tick % interval == 0;
    final targetWorkload = max(config.initialCargoCount, config.robotCount * 2);
    final workloadDeficit = max(0, targetWorkload - activeCargo);
    final maxArrivalsPerTick = max(1, (config.robotCount / 2).ceil());
    final arrivalCount = scheduledArrival
        ? min(maxArrivalsPerTick, max(1, workloadDeficit))
        : min(maxArrivalsPerTick, workloadDeficit);

    if (arrivalCount <= 0) {
      return _CargoArrivalResult.empty();
    }

    final items = <CargoItem>[];
    final tasks = <TransportTask>[];
    final events = <SimulationEvent>[];
    final queuedCargo = <String>[];
    for (var i = 0; i < arrivalCount; i++) {
      final item = _createCargo(
        tick: tick,
        index: state.cargo.length + i + 1,
        config: config,
        random: random,
      ).copyWith(
        status: CargoStatus.waiting,
        currentStationId: inbound.first.id,
      );
      items.add(item);
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.cargoCreated,
          message: scheduledArrival
              ? '${item.priority.name} cargo ${item.id} arrived at ${inbound.first.id}.'
              : 'Task generator released ${item.priority.name} cargo ${item.id} to keep robots busy.',
        ),
      );
      final task = _createTransportTaskForCargo(
        layout: state.scenario.layout,
        item: item,
        pickup: inbound.first,
        tick: tick,
        sequence: state.tasks.length + tasks.length + 1,
        cargo: [...state.cargo, ...items],
        tasks: [...state.tasks, ...tasks],
        allowDiagonal: state.scenario.config.diagonalMovement,
      );
      if (task == null) {
        queuedCargo.add(item.id);
        continue;
      }
      tasks.add(task);
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.taskCreated,
          message:
              'Task for cargo ${item.id}: ${inbound.first.type.name} to ${task.dropoffStationId}.',
        ),
      );
    }

    return _CargoArrivalResult(
      items: items,
      tasks: tasks,
      events: events,
      stationQueues: queuedCargo.isEmpty
          ? const {}
          : {
              inbound.first.id: queuedCargo,
            },
    );
  }

  CargoItem _createCargo({
    required int tick,
    required int index,
    required ScenarioConfig config,
    required SeededRandom random,
  }) {
    final urgent = random.chance(config.urgentCargoProbability);
    final workflow = urgent
        ? CargoWorkflow.urgent
        : random.chance(0.2)
            ? CargoWorkflow.storageOnly
            : CargoWorkflow.standard;
    return CargoItem(
      id: 'C-$tick-${index.toString().padLeft(3, '0')}',
      type: random.pick(const ['Carton', 'Pallet', 'Bin', 'Tote']),
      workflow: workflow,
      priority: urgent ? CargoPriority.urgent : CargoPriority.standard,
      stageIndex: 0,
      status: CargoStatus.processing,
      currentStationId: null,
      createdTick: tick,
    );
  }

  TransportTask? _createTransportTaskForCargo({
    required WarehouseLayout layout,
    required CargoItem item,
    required WarehouseStation pickup,
    required int tick,
    required int sequence,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
    required bool allowDiagonal,
  }) {
    return _createTransportTaskFromLocation(
      layout: layout,
      item: item,
      pickupId: pickup.id,
      pickupPosition: pickup.position,
      tick: tick,
      sequence: sequence,
      cargo: cargo,
      tasks: tasks,
      allowDiagonal: allowDiagonal,
    );
  }

  TransportTask? _createTransportTaskFromLocation({
    required WarehouseLayout layout,
    required CargoItem item,
    required String pickupId,
    required GridPoint pickupPosition,
    required int tick,
    required int sequence,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
    required bool allowDiagonal,
  }) {
    final nextStage = item.nextStage;
    if (nextStage == null) {
      return null;
    }
    final dropoff = _targetForNextStage(
      layout: layout,
      item: item,
      from: pickupPosition,
      nextStage: nextStage,
      cargo: cargo,
      tasks: tasks,
      allowDiagonal: allowDiagonal,
    );
    if (dropoff == null) {
      return null;
    }
    return TransportTask(
      id: 'T-$tick-$sequence',
      cargoId: item.id,
      pickupStationId: pickupId,
      dropoffStationId: dropoff.id,
      pickup: pickupPosition,
      dropoff: dropoff.accessPoint,
      priority: item.priority,
      state: TaskState.waiting,
      createdTick: tick,
    );
  }

  _StorageTarget? _targetForNextStage({
    required WarehouseLayout layout,
    required CargoItem item,
    required GridPoint from,
    required StationType nextStage,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
    required bool allowDiagonal,
  }) {
    if (nextStage == StationType.storage) {
      final shelfSlot = _bestShelfSlotForStorage(
        layout: layout,
        item: item,
        from: from,
        cargo: cargo,
        tasks: tasks,
        allowDiagonal: allowDiagonal,
      );
      if (shelfSlot != null) {
        return _StorageTarget(
          id: shelfSlot.id,
          accessPoint: shelfSlot.accessPoint,
        );
      }
    }

    final station = _nearestStationOfType(layout, from, nextStage);
    if (station == null) {
      return null;
    }
    return _StorageTarget(id: station.id, accessPoint: station.position);
  }

  _StationProcessResult _processStations({
    required SimulationState state,
    required int tick,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
    required Map<String, StationRuntime> stationStates,
  }) {
    final updatedCargo = [...cargo];
    final updatedTasks = [...tasks];
    final events = <SimulationEvent>[];
    var metrics = const SimulationMetrics();

    for (final station in state.scenario.layout.stations) {
      if (station.type == StationType.charging ||
          station.type == StationType.parking) {
        continue;
      }

      var runtime = stationStates[station.id]!;
      if (runtime.queue.length > station.capacity) {
        runtime = runtime.copyWith(
          congestionTicks: runtime.congestionTicks + 1,
        );
      }

      if (runtime.processingCargoId != null) {
        final remaining = runtime.processingTicksRemaining - 1;
        if (remaining > 0) {
          stationStates[station.id] =
              runtime.copyWith(processingTicksRemaining: remaining);
          continue;
        }

        final cargoIndex = updatedCargo.indexWhere(
          (item) => item.id == runtime.processingCargoId,
        );
        if (cargoIndex >= 0) {
          final item = updatedCargo[cargoIndex];
          final nextStage = item.nextStage;
          if (nextStage == null || station.type == StationType.outbound) {
            final completed = item.copyWith(
              status: CargoStatus.completed,
              completedTick: tick,
            );
            updatedCargo[cargoIndex] = completed;
            metrics = metrics.copyWith(
              completedCargoItems: metrics.completedCargoItems + 1,
              totalCargoCompletionTicks:
                  metrics.totalCargoCompletionTicks + tick - item.createdTick,
              urgentCargoCompleted:
                  metrics.urgentCargoCompleted +
                      (item.priority == CargoPriority.urgent ? 1 : 0),
              urgentCargoDelayed:
                  metrics.urgentCargoDelayed +
                      (item.priority == CargoPriority.urgent &&
                              tick - item.createdTick > 120
                          ? 1
                          : 0),
            );
            events.add(
              SimulationEvent(
                tick: tick,
                type: SimulationEventType.cargoDelivered,
                message: 'Cargo ${item.id} completed at ${station.id}.',
              ),
            );
          } else {
            final readyCargo = item.copyWith(
              status: CargoStatus.waiting,
              currentStationId: station.id,
            );
            final task = _createTransportTaskForCargo(
              layout: state.scenario.layout,
              item: readyCargo,
              pickup: station,
              tick: tick,
              sequence: updatedTasks.length + 1,
              cargo: updatedCargo,
              tasks: updatedTasks,
              allowDiagonal: state.scenario.config.diagonalMovement,
            );
            updatedCargo[cargoIndex] = readyCargo;
            if (task != null) {
              updatedTasks.add(
                task,
              );
              events.add(
                SimulationEvent(
                  tick: tick,
                  type: SimulationEventType.taskCreated,
                  message:
                      'Task for cargo ${item.id}: ${station.type.name} to ${task.dropoffStationId}.',
                ),
              );
            }
          }
        }

        runtime = runtime.copyWith(
          processingCargoId: null,
          processingTicksRemaining: 0,
        );
      }

      if (runtime.processingCargoId == null && runtime.queue.isNotEmpty) {
        final nextCargo = runtime.queue.first;
        runtime = runtime.copyWith(
          queue: runtime.queue.skip(1).toList(),
          processingCargoId: nextCargo,
          processingTicksRemaining: max(station.processingTicks, 1),
        );
        final cargoIndex =
            updatedCargo.indexWhere((item) => item.id == nextCargo);
        if (cargoIndex >= 0) {
          updatedCargo[cargoIndex] = updatedCargo[cargoIndex].copyWith(
            status: CargoStatus.processing,
            currentStationId: station.id,
          );
        }
        events.add(
          SimulationEvent(
            tick: tick,
            type: SimulationEventType.stationProcessing,
            message: '${station.id} started processing cargo $nextCargo.',
          ),
        );
      }

      stationStates[station.id] = runtime;
    }

    return _StationProcessResult(
      cargo: updatedCargo,
      tasks: updatedTasks,
      events: events,
      metricsDelta: metrics,
    );
  }

  _DispatchResult _dispatchTasks({
    required SimulationState state,
    required int tick,
    required List<Robot> robots,
    required List<TransportTask> tasks,
    required List<CargoItem> cargo,
    required SimulationMetrics metrics,
  }) {
    final updatedRobots = [...robots];
    final updatedTasks = [...tasks];
    final events = <SimulationEvent>[];
    var updatedMetrics = metrics;
    final assignedTaskIds = <String>{};

    final robotOrder = updatedRobots
        .where(
          (robot) =>
              robot.isAvailable || robot.state == RobotState.waitingForCharger,
        )
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    for (final robot in robotOrder) {
      if (robot.state == RobotState.waitingForCharger ||
          robot.battery < state.scenario.config.energy.lowBatteryThreshold) {
        final chargerPlan = _routeToCharger(
          state: state,
          robot: robot,
          robots: updatedRobots,
        );
        if (chargerPlan != null) {
          final index = updatedRobots.indexWhere((item) => item.id == robot.id);
          updatedRobots[index] = robot.copyWith(
            state: RobotState.movingToCharger,
            route: chargerPlan.path,
            assignedChargerId: chargerPlan.station.id,
            trafficCooldownTicks: 0,
          );
        } else if (!_canReachAnyChargerWithBattery(
          state: state,
          robot: robot,
        )) {
          final index = updatedRobots.indexWhere((item) => item.id == robot.id);
          updatedRobots[index] = robot.copyWith(
            battery: 0,
            state: RobotState.emergencyStop,
            route: const [],
            trafficCooldownTicks: 0,
          );
          updatedMetrics = updatedMetrics.copyWith(
            emergencyBatteryFailures:
                updatedMetrics.emergencyBatteryFailures + 1,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.emergencyStop,
              message: '${robot.id} cannot reach an available charger.',
            ),
          );
        } else if (robot.state != RobotState.waitingForCharger) {
          final index = updatedRobots.indexWhere((item) => item.id == robot.id);
          updatedRobots[index] = robot.copyWith(
            state: RobotState.waitingForCharger,
            route: const [],
            trafficCooldownTicks: 0,
          );
        }
        continue;
      }

      _TaskPlan? bestPlan;
      var needsChargeBeforeTask = false;
      for (var i = 0; i < updatedTasks.length; i++) {
        final task = updatedTasks[i];
        if (task.state != TaskState.waiting || assignedTaskIds.contains(task.id)) {
          continue;
        }
        final score = _scoreTask(
          state: state,
          robot: robot,
          task: task,
          tick: tick,
          robots: updatedRobots,
          occupied: updatedRobots
              .where((other) => other.id != robot.id)
              .map((other) => other.position)
              .toSet(),
        );
        final plan = score.plan;
        if (plan == null) {
          final rejection =
              score.rejection ?? _TaskPlanRejection.noPathToPickup;
          if (rejection == _TaskPlanRejection.needsChargeReserve) {
            needsChargeBeforeTask = true;
          }
          updatedTasks[i] = task.copyWith(
            unavailableReason: _taskPlanRejectionMessage(rejection),
          );
          if (_countsAsEnergyRejection(rejection)) {
            updatedMetrics = updatedMetrics.copyWith(
              energyRejectedTasks: updatedMetrics.energyRejectedTasks + 1,
            );
          }
          continue;
        }
        if (bestPlan == null || plan.score > bestPlan.score) {
          bestPlan = plan;
        }
      }

      if (bestPlan == null) {
        final chargerPlan = _routeToCharger(
          state: state,
          robot: robot,
          robots: updatedRobots,
          opportunistic: !needsChargeBeforeTask,
        );
        if (chargerPlan != null) {
          final robotIndex =
              updatedRobots.indexWhere((item) => item.id == robot.id);
          updatedRobots[robotIndex] = robot.copyWith(
            state: RobotState.movingToCharger,
            route: chargerPlan.path,
            assignedChargerId: chargerPlan.station.id,
            trafficCooldownTicks: 0,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.routeReplanned,
              message: needsChargeBeforeTask
                  ? '${robot.id} needs charge reserve before taking a waiting task.'
                  : '${robot.id} is free and topping up at ${chargerPlan.station.id}.',
            ),
          );
        }
        continue;
      }

      final selectedPlan = bestPlan;
      assignedTaskIds.add(selectedPlan.task.id);
      final robotIndex = updatedRobots.indexWhere((item) => item.id == robot.id);
      final taskIndex =
          updatedTasks.indexWhere((item) => item.id == selectedPlan.task.id);

      updatedRobots[robotIndex] = robot.copyWith(
        state: RobotState.movingToPickup,
        currentTaskId: selectedPlan.task.id,
        route: selectedPlan.pathToPickup,
        trafficCooldownTicks: 0,
      );
      updatedTasks[taskIndex] = selectedPlan.task.copyWith(
        state: TaskState.assigned,
        assignedRobotId: robot.id,
        assignedTick: tick,
        unavailableReason: null,
      );
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.taskAssigned,
          message:
              '${robot.id} assigned ${selectedPlan.task.id} (score ${selectedPlan.score.toStringAsFixed(1)}).',
        ),
      );
    }

    return _DispatchResult(
      robots: updatedRobots,
      tasks: updatedTasks,
      metrics: updatedMetrics,
      events: events,
    );
  }

  _RouteResult _ensureRoutes({
    required SimulationState state,
    required int tick,
    required List<Robot> robots,
    required List<TransportTask> tasks,
  }) {
    final updated = [...robots];
    final events = <SimulationEvent>[];
    var metrics = const SimulationMetrics();

    for (var i = 0; i < updated.length; i++) {
      final robot = updated[i];
      if (robot.trafficCooldownTicks > 0) {
        continue;
      }
      if (robot.route.isNotEmpty) {
        continue;
      }

      final destination = _routeDestinationFor(
        robot: robot,
        tasks: tasks,
        layout: state.scenario.layout,
      );
      if (destination == null) {
        continue;
      }
      if (robot.position == destination) {
        continue;
      }
      final result = _pathfinder.findPath(
        layout: state.scenario.layout,
        start: robot.position,
        goal: destination,
        allowDiagonal: state.scenario.config.diagonalMovement,
      );
      if (result.found) {
        updated[i] = robot.copyWith(
          route: result.path,
          state: _stateForDestination(
            robot: robot,
            destination: destination,
            layout: state.scenario.layout,
          ),
        );
        metrics = metrics.copyWith(
          routeReplanningCount: metrics.routeReplanningCount + 1,
        );
        events.add(
          SimulationEvent(
            tick: tick,
            type: SimulationEventType.routeReplanned,
            message: '${robot.id} replanned route to $destination.',
          ),
        );
      }
    }

    return _RouteResult(
      robots: updated,
      events: events,
      metricsDelta: metrics,
    );
  }

  _MovementResult _moveRobots({
    required SimulationState state,
    required int tick,
    required List<Robot> robots,
    required List<TransportTask> tasks,
    required List<CargoItem> cargo,
    required Map<String, StationRuntime> stationStates,
    required SimulationMetrics metrics,
  }) {
    var updatedRobots = robots.map((robot) => robot).toList();
    var updatedTasks = tasks.map((task) => task).toList();
    var updatedCargo = cargo.map((item) => item).toList();
    var updatedMetrics = metrics;
    final events = <SimulationEvent>[];
    final destinations = <String, GridPoint>{};
    for (final robot in updatedRobots) {
      final destination = _routeDestinationFor(
        robot: robot,
        tasks: updatedTasks,
        layout: state.scenario.layout,
      );
      if (destination != null) {
        destinations[robot.id] = destination;
      }
    }

    final trafficPlan = _TrafficReservationPlanner(
      layout: state.scenario.layout,
      tick: tick,
      robots: updatedRobots,
      tasks: updatedTasks,
      destinations: destinations,
      allowDiagonal: state.scenario.config.diagonalMovement,
    ).plan();
    events.addAll(trafficPlan.events);
    updatedMetrics = updatedMetrics.copyWith(
      routeConflictCount:
          updatedMetrics.routeConflictCount + trafficPlan.conflictCount,
    );

    for (var i = 0; i < updatedRobots.length; i++) {
      var robot = updatedRobots[i];

      if (robot.state == RobotState.emergencyStop) {
        continue;
      }

      if (robot.state == RobotState.charging) {
        final charged = min(
          robot.energyCapacity,
          robot.battery + state.scenario.config.energy.chargeRate,
        );
        robot = robot.copyWith(battery: charged);
        updatedMetrics = updatedMetrics.copyWith(
          robotChargingTicks: updatedMetrics.robotChargingTicks + 1,
          chargerOccupiedTicks: updatedMetrics.chargerOccupiedTicks + 1,
        );
        if (charged >= robot.energyCapacity) {
          robot = robot.copyWith(
            state: RobotState.idle,
            assignedChargerId: null,
            route: const [],
            trafficCooldownTicks: 0,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.chargingCompleted,
              message: '${robot.id} completed charging.',
            ),
          );
        }
        updatedRobots[i] = robot;
        continue;
      }

      final target = trafficPlan.approvedMoves[robot.id];
      if (target != null) {
        final wasLoaded = robot.isCarryingCargo;
        final cost = _movementCost(
          from: robot.position,
          to: target,
          loaded: wasLoaded,
          config: state.scenario.config,
        );
        if (robot.battery < cost) {
          robot = robot.copyWith(
            battery: 0,
            state: RobotState.emergencyStop,
            route: const [],
            trafficCooldownTicks: 0,
          );
          updatedMetrics = updatedMetrics.copyWith(
            emergencyBatteryFailures:
                updatedMetrics.emergencyBatteryFailures + 1,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.emergencyStop,
              message:
                  '${robot.id} stopped before $target because its battery could not pay the next move.',
            ),
          );
          updatedRobots[i] = robot;
          continue;
        }

        robot = robot.copyWith(
          position: target,
          route: trafficPlan.remainingRoutes[robot.id] ??
              robot.route.skip(1).toList(),
          state: _movementState(robot),
          battery: _drain(robot.battery, cost),
          totalEnergyConsumed: robot.totalEnergyConsumed + cost,
          totalTravelledDistance: robot.totalTravelledDistance + 1,
          loadedTravelledDistance:
              robot.loadedTravelledDistance + (wasLoaded ? 1 : 0),
          emptyTravelledDistance:
              robot.emptyTravelledDistance + (wasLoaded ? 0 : 1),
          waitingTicks: 0,
          trafficCooldownTicks: 0,
        );
        updatedMetrics = updatedMetrics.copyWith(
          totalTravelledDistance: updatedMetrics.totalTravelledDistance + 1,
          loadedTravelledDistance:
              updatedMetrics.loadedTravelledDistance + (wasLoaded ? 1 : 0),
          emptyTravelledDistance:
              updatedMetrics.emptyTravelledDistance + (wasLoaded ? 0 : 1),
          totalEnergyConsumed: updatedMetrics.totalEnergyConsumed + cost,
          robotMovingTicks: updatedMetrics.robotMovingTicks + 1,
        );
      } else if (trafficPlan.waitingRobotIds.contains(robot.id)) {
        final waitCost = state.scenario.config.energy.waitCost;
        if (robot.battery <= waitCost) {
          robot = robot.copyWith(
            battery: 0,
            state: RobotState.emergencyStop,
            route: const [],
            trafficCooldownTicks: 0,
          );
          updatedMetrics = updatedMetrics.copyWith(
            emergencyBatteryFailures:
                updatedMetrics.emergencyBatteryFailures + 1,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.emergencyStop,
              message:
                  '${robot.id} stopped while waiting because its battery was depleted.',
            ),
          );
          updatedRobots[i] = robot;
          continue;
        }
        robot = robot.copyWith(
          state: RobotState.waitingForPath,
          route: trafficPlan.remainingRoutes[robot.id] ?? robot.route,
          battery: _drain(robot.battery, waitCost),
          totalEnergyConsumed: robot.totalEnergyConsumed + waitCost,
          waitingTicks: robot.waitingTicks + 1,
          trafficCooldownTicks: max(0, robot.trafficCooldownTicks - 1),
        );
        updatedMetrics = updatedMetrics.copyWith(
          totalEnergyConsumed: updatedMetrics.totalEnergyConsumed + waitCost,
        );
      } else if (robot.state == RobotState.idle) {
        updatedMetrics = updatedMetrics.copyWith(
          robotIdleTicks: updatedMetrics.robotIdleTicks + 1,
        );
      } else if (robot.state == RobotState.waitingForPath) {
        final waitCost = state.scenario.config.energy.waitCost;
        if (robot.battery <= waitCost) {
          robot = robot.copyWith(
            battery: 0,
            state: RobotState.emergencyStop,
            route: const [],
            trafficCooldownTicks: 0,
          );
          updatedMetrics = updatedMetrics.copyWith(
            emergencyBatteryFailures:
                updatedMetrics.emergencyBatteryFailures + 1,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.emergencyStop,
              message:
                  '${robot.id} stopped while waiting because its battery was depleted.',
            ),
          );
          updatedRobots[i] = robot;
          continue;
        }
        robot = robot.copyWith(
          battery: _drain(robot.battery, waitCost),
          totalEnergyConsumed: robot.totalEnergyConsumed + waitCost,
          waitingTicks: robot.waitingTicks + 1,
          trafficCooldownTicks: max(0, robot.trafficCooldownTicks - 1),
        );
        updatedMetrics = updatedMetrics.copyWith(
          totalEnergyConsumed: updatedMetrics.totalEnergyConsumed + waitCost,
        );
      } else if (robot.state == RobotState.waitingForCharger) {
        updatedMetrics = updatedMetrics.copyWith(
          chargerQueueTicks: updatedMetrics.chargerQueueTicks + 1,
        );
      }

      if (robot.battery <= 0 &&
          !_isReadyToStartChargingAtDock(robot)) {
        robot = robot.copyWith(
          battery: 0,
          state: RobotState.emergencyStop,
          route: const [],
          trafficCooldownTicks: 0,
        );
        updatedMetrics = updatedMetrics.copyWith(
          emergencyBatteryFailures:
              updatedMetrics.emergencyBatteryFailures + 1,
        );
        events.add(
          SimulationEvent(
            tick: tick,
            type: SimulationEventType.emergencyStop,
            message: '${robot.id} entered emergency stop after battery failure.',
          ),
        );
        updatedRobots[i] = robot;
        continue;
      }

      final interaction = _handleArrival(
        state: state,
        tick: tick,
        robot: robot,
        robots: updatedRobots,
        tasks: updatedTasks,
        cargo: updatedCargo,
        stationStates: stationStates,
        metrics: updatedMetrics,
      );
      robot = interaction.robot;
      updatedTasks = interaction.tasks;
      updatedCargo = interaction.cargo;
      updatedMetrics = interaction.metrics;
      events.addAll(interaction.events);

      if (robot.state == RobotState.idle &&
          robot.currentTaskId == null &&
          robot.carriedCargoId == null &&
          robot.assignedChargerId == null) {
        final canReachCharger = _canReachAnyChargerWithBattery(
          state: state,
          robot: robot,
        );
        if (!canReachCharger) {
          robot = robot.copyWith(
            battery: 0,
            state: RobotState.emergencyStop,
            route: const [],
            trafficCooldownTicks: 0,
          );
          updatedMetrics = updatedMetrics.copyWith(
            emergencyBatteryFailures:
                updatedMetrics.emergencyBatteryFailures + 1,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.emergencyStop,
              message:
                  '${robot.id} cannot reach a charger after completing work.',
            ),
          );
          updatedRobots[i] = robot;
          continue;
        }

        final mustCharge = _mustChargeBeforeMoreWork(
          state: state,
          tick: tick,
          robot: robot,
          robots: updatedRobots,
          tasks: updatedTasks,
        );
        final plan = _routeToCharger(
          state: state,
          robot: robot,
          robots: updatedRobots,
          opportunistic: !mustCharge,
        );
        if (plan != null) {
          robot = robot.copyWith(
            state: RobotState.movingToCharger,
            route: plan.path,
            assignedChargerId: plan.station.id,
            trafficCooldownTicks: 0,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.routeReplanned,
              message: mustCharge
                  ? '${robot.id} heads to ${plan.station.id} before taking more work.'
                  : '${robot.id} is free and topping up at ${plan.station.id}.',
            ),
          );
        } else if (mustCharge) {
          robot = robot.copyWith(
            state: RobotState.waitingForCharger,
            route: const [],
            trafficCooldownTicks: 0,
          );
          events.add(
            SimulationEvent(
              tick: tick,
              type: SimulationEventType.routeBlocked,
              message:
                  '${robot.id} is waiting for a charger route before more work.',
            ),
          );
        }
      }

      updatedRobots[i] = robot;
    }

    return _MovementResult(
      robots: updatedRobots,
      tasks: updatedTasks,
      cargo: updatedCargo,
      metrics: updatedMetrics,
      events: events,
      reservations: trafficPlan.nextReservations,
    );
  }

  _ArrivalInteraction _handleArrival({
    required SimulationState state,
    required int tick,
    required Robot robot,
    required List<Robot> robots,
    required List<TransportTask> tasks,
    required List<CargoItem> cargo,
    required Map<String, StationRuntime> stationStates,
    required SimulationMetrics metrics,
  }) {
    var updatedRobot = robot;
    final updatedTasks = [...tasks];
    final updatedCargo = [...cargo];
    var updatedMetrics = metrics;
    final events = <SimulationEvent>[];

    if (updatedRobot.state == RobotState.movingToCharger &&
        updatedRobot.route.isEmpty) {
      updatedRobot = updatedRobot.copyWith(state: RobotState.charging);
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.chargingStarted,
          message: '${updatedRobot.id} started charging.',
        ),
      );
      return _ArrivalInteraction(
        robot: updatedRobot,
        tasks: updatedTasks,
        cargo: updatedCargo,
        metrics: updatedMetrics,
        events: events,
      );
    }

    if (updatedRobot.state == RobotState.returningToBase &&
        updatedRobot.route.isEmpty) {
      updatedRobot = updatedRobot.copyWith(state: RobotState.idle);
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.robotReturnedToBase,
          message: '${updatedRobot.id} returned to base.',
        ),
      );
      return _ArrivalInteraction(
        robot: updatedRobot,
        tasks: updatedTasks,
        cargo: updatedCargo,
        metrics: updatedMetrics,
        events: events,
      );
    }

    if (updatedRobot.currentTaskId == null) {
      return _ArrivalInteraction(
        robot: updatedRobot,
        tasks: updatedTasks,
        cargo: updatedCargo,
        metrics: updatedMetrics,
        events: events,
      );
    }

    final taskIndex =
        updatedTasks.indexWhere((task) => task.id == updatedRobot.currentTaskId);
    if (taskIndex < 0) {
      return _ArrivalInteraction(
        robot: updatedRobot.copyWith(
          state: RobotState.idle,
          currentTaskId: null,
          route: const [],
        ),
        tasks: updatedTasks,
        cargo: updatedCargo,
        metrics: updatedMetrics,
        events: events,
      );
    }

    final task = updatedTasks[taskIndex];
    if (updatedRobot.carriedCargoId == null &&
        updatedRobot.position == task.pickup &&
        updatedRobot.route.isEmpty) {
      final cargoIndex =
          updatedCargo.indexWhere((item) => item.id == task.cargoId);
      if (cargoIndex >= 0) {
        updatedCargo[cargoIndex] = updatedCargo[cargoIndex].copyWith(
          status: CargoStatus.inTransport,
          currentStationId: null,
        );
      }
      final pathToDropoff = _pathfinder.findPath(
        layout: state.scenario.layout,
        start: updatedRobot.position,
        goal: task.dropoff,
        allowDiagonal: state.scenario.config.diagonalMovement,
        extraBlocked: _dynamicObstacles(
          robots: robots,
          robot: updatedRobot,
          allowedDestinations: {task.dropoff},
        ),
      );
      updatedRobot = updatedRobot.copyWith(
        state: RobotState.movingToDestination,
        carriedCargoId: task.cargoId,
        route: pathToDropoff.path,
      );
      updatedTasks[taskIndex] = task.copyWith(
        state: TaskState.cargoInTransport,
      );
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.cargoPickedUp,
          message: '${updatedRobot.id} picked up cargo ${task.cargoId}.',
        ),
      );
    } else if (updatedRobot.carriedCargoId != null &&
        updatedRobot.position == task.dropoff &&
        updatedRobot.route.isEmpty) {
      final cargoIndex =
          updatedCargo.indexWhere((item) => item.id == task.cargoId);
      final shelfSlot =
          state.scenario.layout.shelfSlotById(task.dropoffStationId);
      if (cargoIndex >= 0) {
        final item = updatedCargo[cargoIndex];
        final advancedCargo = item.copyWith(
          stageIndex: item.stageIndex + 1,
          currentStationId: task.dropoffStationId,
        );
        if (shelfSlot != null) {
          if (advancedCargo.nextStage == null) {
            updatedCargo[cargoIndex] = advancedCargo.copyWith(
              status: CargoStatus.completed,
              completedTick: tick,
            );
            updatedMetrics = updatedMetrics.copyWith(
              completedCargoItems: updatedMetrics.completedCargoItems + 1,
              totalCargoCompletionTicks:
                  updatedMetrics.totalCargoCompletionTicks +
                      tick -
                      item.createdTick,
              urgentCargoCompleted:
                  updatedMetrics.urgentCargoCompleted +
                      (item.priority == CargoPriority.urgent ? 1 : 0),
              urgentCargoDelayed:
                  updatedMetrics.urgentCargoDelayed +
                      (item.priority == CargoPriority.urgent &&
                              tick - item.createdTick > 120
                          ? 1
                          : 0),
            );
            events.add(
              SimulationEvent(
                tick: tick,
                type: SimulationEventType.cargoDelivered,
                message:
                    'Cargo ${task.cargoId} stored on ${shelfSlot.id} and completed.',
              ),
            );
          } else {
            final waitingCargo = advancedCargo.copyWith(
              status: CargoStatus.waiting,
            );
            updatedCargo[cargoIndex] = waitingCargo;
            final nextTask = _createTransportTaskFromLocation(
              layout: state.scenario.layout,
              item: waitingCargo,
              pickupId: shelfSlot.id,
              pickupPosition: shelfSlot.accessPoint,
              tick: tick,
              sequence: updatedTasks.length + 1,
              cargo: updatedCargo,
              tasks: updatedTasks,
              allowDiagonal: state.scenario.config.diagonalMovement,
            );
            if (nextTask != null) {
              updatedTasks.add(nextTask);
              events.add(
                SimulationEvent(
                  tick: tick,
                  type: SimulationEventType.taskCreated,
                  message:
                      'Task for cargo ${task.cargoId}: ${shelfSlot.id} to ${nextTask.dropoffStationId}.',
                ),
              );
            }
          }
        } else {
          updatedCargo[cargoIndex] = advancedCargo.copyWith(
            status: CargoStatus.processing,
          );
          final runtime = stationStates[task.dropoffStationId];
          if (runtime != null) {
            stationStates[task.dropoffStationId] = runtime.copyWith(
              queue: [...runtime.queue, task.cargoId],
            );
          }
        }
      }
      updatedTasks[taskIndex] = task.copyWith(
        state: TaskState.delivered,
        completedTick: tick,
      );
      updatedMetrics = updatedMetrics.copyWith(
        completedTransportTasks: updatedMetrics.completedTransportTasks + 1,
        totalTaskWaitingTicks:
            updatedMetrics.totalTaskWaitingTicks + tick - task.createdTick,
      );
      updatedRobot = updatedRobot.copyWith(
        state: RobotState.idle,
        currentTaskId: null,
        carriedCargoId: null,
        route: const [],
        completedTaskCount: updatedRobot.completedTaskCount + 1,
      );
      events.add(
        SimulationEvent(
          tick: tick,
          type: SimulationEventType.cargoDelivered,
          message:
              '${updatedRobot.id} delivered cargo ${task.cargoId} to ${task.dropoffStationId}.',
        ),
      );
    }

    return _ArrivalInteraction(
      robot: updatedRobot,
      tasks: updatedTasks,
      cargo: updatedCargo,
      metrics: updatedMetrics,
      events: events,
    );
  }

  _TaskScore _scoreTask({
    required SimulationState state,
    required Robot robot,
    required TransportTask task,
    required int tick,
    required List<Robot> robots,
    required Set<GridPoint> occupied,
  }) {
    final toPickup = _pathfinder.findPath(
      layout: state.scenario.layout,
      start: robot.position,
      goal: task.pickup,
      allowDiagonal: state.scenario.config.diagonalMovement,
      extraBlocked: occupied,
    );
    if (!toPickup.found && robot.position != task.pickup) {
      return const _TaskScore.rejected(_TaskPlanRejection.noPathToPickup);
    }
    final toDropoff = _pathfinder.findPath(
      layout: state.scenario.layout,
      start: task.pickup,
      goal: task.dropoff,
      allowDiagonal: state.scenario.config.diagonalMovement,
      extraBlocked: occupied.difference({task.pickup}),
    );
    if (!toDropoff.found && task.pickup != task.dropoff) {
      return const _TaskScore.rejected(_TaskPlanRejection.noPathToDropoff);
    }
    final reserveEnergy = _bestChargerReserveEnergy(
      state: state,
      robot: robot,
      robots: robots,
      from: task.dropoff,
      occupied: occupied.difference({task.dropoff}),
      includeTrafficReserve: true,
    );
    if (reserveEnergy == null) {
      return const _TaskScore.rejected(
        _TaskPlanRejection.noReachableChargerAfterDropoff,
      );
    }
    final routeEnergy = _routeEnergyCost(
          start: robot.position,
          path: toPickup.path,
          loaded: false,
          config: state.scenario.config,
        ) +
        _routeEnergyCost(
          start: task.pickup,
          path: toDropoff.path,
          loaded: true,
          config: state.scenario.config,
        );
    final requiredEnergy = _withTrafficReserve(routeEnergy) +
        reserveEnergy +
        state.scenario.config.energy.actionCost * 2 +
        state.scenario.config.energy.safetyReserve;
    if (robot.battery < requiredEnergy) {
      return const _TaskScore.rejected(_TaskPlanRejection.needsChargeReserve);
    }

    final priorityWeight = task.priority == CargoPriority.urgent ? 650 : 280;
    final waitingWeight = (tick - task.createdTick) * 4.0;
    final distancePenalty = (toPickup.cost + toDropoff.cost) * 8;
    final score = priorityWeight + waitingWeight - distancePenalty;
    return _TaskScore.plan(
      _TaskPlan(
        task: task,
        pathToPickup: toPickup.path,
        score: score,
      ),
    );
  }

  double? _bestChargerReserveEnergy({
    required SimulationState state,
    required Robot? robot,
    required List<Robot> robots,
    required GridPoint from,
    required Set<GridPoint> occupied,
    bool includeTrafficReserve = false,
  }) {
    double? evaluate({required bool skipReserved}) {
      double? bestEnergy;
      for (final charger
          in state.scenario.layout.stationsOfType(StationType.charging)) {
        if (skipReserved &&
            robot != null &&
            _chargerReservedByOther(robots, robot, charger)) {
          continue;
        }
        final dock = _chargerDockFor(state.scenario.layout, charger);
        if (dock == null) {
          continue;
        }
        final result = _pathfinder.findPath(
          layout: state.scenario.layout,
          start: from,
          goal: dock,
          allowDiagonal: state.scenario.config.diagonalMovement,
          extraBlocked: occupied.difference({dock}),
        );
        if (!result.found && from != dock) {
          continue;
        }
        var energy = _routeEnergyCost(
          start: from,
          path: result.path,
          loaded: false,
          config: state.scenario.config,
        );
        if (includeTrafficReserve) {
          energy = _withTrafficReserve(energy);
        }
        if (bestEnergy == null || energy < bestEnergy) {
          bestEnergy = energy;
        }
      }
      return bestEnergy;
    }

    return evaluate(skipReserved: true) ?? evaluate(skipReserved: false);
  }

  _ChargerPlan? _routeToCharger({
    required SimulationState state,
    required Robot robot,
    required List<Robot> robots,
    bool opportunistic = false,
  }) {
    if (opportunistic && !_shouldTopUpWhenFree(state, robot)) {
      return null;
    }

    _ChargerPlan? best;
    for (final charger
        in state.scenario.layout.stationsOfType(StationType.charging)) {
      if (_chargerReservedByOther(robots, robot, charger)) {
        continue;
      }
      final dock = _chargerDockFor(state.scenario.layout, charger);
      if (dock == null) {
        continue;
      }
      final result = _pathfinder.findPath(
        layout: state.scenario.layout,
        start: robot.position,
        goal: dock,
        allowDiagonal: state.scenario.config.diagonalMovement,
        extraBlocked: _dynamicObstacles(robots: robots, robot: robot),
      );
      if (!result.found && robot.position != dock) {
        continue;
      }
      final routeEnergy = _routeEnergyCost(
        start: robot.position,
        path: result.path,
        loaded: false,
        config: state.scenario.config,
      );
      final plannedRouteEnergy =
          opportunistic ? _withTrafficReserve(routeEnergy) : routeEnergy;
      final arrivalReserve = opportunistic
          ? state.scenario.config.energy.safetyReserve
          : 0.0;
      if (robot.position != dock &&
          robot.battery < plannedRouteEnergy + arrivalReserve) {
        continue;
      }
      final plan = _ChargerPlan(
        station: charger,
        dock: dock,
        path: result.path,
        cost: routeEnergy,
      );
      if (best == null || plan.cost < best.cost) {
        best = plan;
      }
    }
    return best;
  }

  bool _shouldTopUpWhenFree(SimulationState state, Robot robot) {
    return robot.isAvailable &&
        robot.battery <
            min(
              robot.energyCapacity,
              state.scenario.config.energy.opportunisticChargeThreshold,
            );
  }

  bool _mustChargeBeforeMoreWork({
    required SimulationState state,
    required int tick,
    required Robot robot,
    required List<Robot> robots,
    required List<TransportTask> tasks,
  }) {
    if (robot.battery < state.scenario.config.energy.lowBatteryThreshold) {
      return true;
    }

    var sawChargeReserveProblem = false;
    final occupied = robots
        .where((other) => other.id != robot.id)
        .map((other) => other.position)
        .toSet();
    for (final task in tasks) {
      if (task.state != TaskState.waiting) {
        continue;
      }
      final score = _scoreTask(
        state: state,
        robot: robot,
        task: task,
        tick: tick,
        robots: robots,
        occupied: occupied,
      );
      if (score.plan != null) {
        return false;
      }
      if (score.rejection == _TaskPlanRejection.needsChargeReserve) {
        sawChargeReserveProblem = true;
      }
    }
    return sawChargeReserveProblem;
  }

  bool _canReachAnyChargerWithBattery({
    required SimulationState state,
    required Robot robot,
  }) {
    final reserveEnergy = _bestChargerReserveEnergy(
      state: state,
      robot: robot,
      robots: const [],
      from: robot.position,
      occupied: const {},
      includeTrafficReserve: false,
    );
    if (reserveEnergy == null) {
      return false;
    }
    return robot.battery >= reserveEnergy;
  }

  bool _chargerReservedByOther(
    List<Robot> robots,
    Robot robot,
    WarehouseStation charger,
  ) {
    return robots.any(
      (other) =>
          other.id != robot.id &&
          other.assignedChargerId == charger.id &&
          other.state != RobotState.emergencyStop,
    );
  }

  GridPoint? _chargerDockFor(
    WarehouseLayout layout,
    WarehouseStation charger,
  ) {
    final position = charger.position;
    final candidates = [
      GridPoint(position.x, position.y - 1),
      GridPoint(position.x + 1, position.y),
      GridPoint(position.x - 1, position.y),
      GridPoint(position.x, position.y + 1),
    ];

    for (final point in candidates) {
      if (layout.isInside(point) &&
          !layout.isBlocked(point) &&
          layout.stationAt(point) == null) {
        return point;
      }
    }
    return null;
  }

  WarehouseStation? _nearestStationOfType(
    WarehouseLayout layout,
    GridPoint from,
    StationType type,
  ) {
    final stations = layout.stationsOfType(type);
    if (stations.isEmpty) {
      return null;
    }
    stations.sort(
      (a, b) => a.position
          .manhattanDistance(from)
          .compareTo(b.position.manhattanDistance(from)),
    );
    return stations.first;
  }

  ShelfStorageSlot? _bestShelfSlotForStorage({
    required WarehouseLayout layout,
    required CargoItem item,
    required GridPoint from,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
    required bool allowDiagonal,
  }) {
    final stageAfterStorage = item.copyWith(
      stageIndex: item.stageIndex + 1,
    ).nextStage;
    final candidates = <_ShelfSlotPlan>[];
    for (final slot in layout.shelfStorageSlots) {
      if (_shelfSlotLoad(slot: slot, cargo: cargo, tasks: tasks) >=
          slot.capacity) {
        continue;
      }
      final path = _pathfinder.findPath(
        layout: layout,
        start: from,
        goal: slot.accessPoint,
        allowDiagonal: allowDiagonal,
      );
      if (!path.found && from != slot.accessPoint) {
        continue;
      }

      var totalCost = path.cost;
      if (stageAfterStorage != null) {
        final nextStation = _nearestReachableStationOfType(
          layout: layout,
          from: slot.accessPoint,
          type: stageAfterStorage,
          allowDiagonal: allowDiagonal,
        );
        if (nextStation == null) {
          continue;
        }
        totalCost +=
            slot.accessPoint.manhattanDistance(nextStation.position) * 0.35;
      }

      candidates.add(_ShelfSlotPlan(slot: slot, cost: totalCost));
    }
    if (candidates.isEmpty) {
      return null;
    }

    candidates.sort((a, b) {
      final cost = a.cost.compareTo(b.cost);
      if (cost != 0) {
        return cost;
      }
      return a.slot.id.compareTo(b.slot.id);
    });
    return candidates.first.slot;
  }

  WarehouseStation? _nearestReachableStationOfType({
    required WarehouseLayout layout,
    required GridPoint from,
    required StationType type,
    required bool allowDiagonal,
  }) {
    final reachable = <_StationPlan>[];
    for (final station in layout.stationsOfType(type)) {
      final path = _pathfinder.findPath(
        layout: layout,
        start: from,
        goal: station.position,
        allowDiagonal: allowDiagonal,
      );
      if (!path.found && from != station.position) {
        continue;
      }
      reachable.add(_StationPlan(station: station, cost: path.cost));
    }
    if (reachable.isEmpty) {
      return null;
    }
    reachable.sort((a, b) {
      final cost = a.cost.compareTo(b.cost);
      if (cost != 0) {
        return cost;
      }
      return a.station.id.compareTo(b.station.id);
    });
    return reachable.first.station;
  }

  int _shelfSlotLoad({
    required ShelfStorageSlot slot,
    required List<CargoItem> cargo,
    required List<TransportTask> tasks,
  }) {
    final storedCargo = cargo.where(
      (item) =>
          item.currentStationId == slot.id &&
          item.status != CargoStatus.failed,
    );
    final inboundReservations = tasks.where(
      (task) =>
          task.dropoffStationId == slot.id &&
          (task.state == TaskState.waiting ||
              task.state == TaskState.assigned ||
              task.state == TaskState.robotMovingToPickup ||
              task.state == TaskState.cargoInTransport),
    );
    return storedCargo.length + inboundReservations.length;
  }

  TransportTask? _taskById(List<TransportTask> tasks, String id) {
    for (final task in tasks) {
      if (task.id == id) {
        return task;
      }
    }
    return null;
  }

  GridPoint? _routeDestinationFor({
    required Robot robot,
    required List<TransportTask> tasks,
    required WarehouseLayout layout,
  }) {
    if (robot.currentTaskId != null) {
      final task = _taskById(tasks, robot.currentTaskId!);
      if (task == null) {
        return null;
      }
      return robot.carriedCargoId == null ? task.pickup : task.dropoff;
    }
    if (robot.assignedChargerId != null) {
      for (final station in layout.stations) {
        if (station.id == robot.assignedChargerId) {
          return _chargerDockFor(layout, station);
        }
      }
    }
    if (robot.isAvailable) {
      final homeBase = _homeBaseFor(layout, robot);
      if (homeBase != null && robot.position != homeBase) {
        return homeBase;
      }
    }
    return null;
  }

  GridPoint? _homeBaseFor(WarehouseLayout layout, Robot robot) {
    if (layout.parkingPoints.isEmpty) {
      return null;
    }

    final match = RegExp(r'(\d+)$').firstMatch(robot.id);
    final parsedIndex = int.tryParse(match?.group(1) ?? '');
    if (parsedIndex != null && parsedIndex > 0) {
      final parkingIndex = (parsedIndex - 1) % layout.parkingPoints.length;
      return layout.parkingPoints[parkingIndex];
    }

    return layout.parkingPoints.reduce((best, point) {
      final bestDistance = best.manhattanDistance(robot.position);
      final pointDistance = point.manhattanDistance(robot.position);
      return pointDistance < bestDistance ? point : best;
    });
  }

  Set<GridPoint> _dynamicObstacles({
    required List<Robot> robots,
    required Robot robot,
    Set<GridPoint> allowedDestinations = const {},
  }) {
    return robots
        .where((other) => other.id != robot.id)
        .map((other) => other.position)
        .where((position) => !allowedDestinations.contains(position))
        .toSet();
  }

  RobotState _stateForDestination({
    required Robot robot,
    required GridPoint destination,
    required WarehouseLayout layout,
  }) {
    if (robot.assignedChargerId != null && robot.currentTaskId == null) {
      return RobotState.movingToCharger;
    }
    if (robot.carriedCargoId != null) {
      return RobotState.movingToDestination;
    }
    if (robot.currentTaskId != null) {
      return RobotState.movingToPickup;
    }
    final homeBase = _homeBaseFor(layout, robot);
    if (homeBase != null && destination == homeBase) {
      return RobotState.returningToBase;
    }
    return robot.state;
  }

  RobotState _movementState(Robot robot) {
    if (robot.assignedChargerId != null && robot.currentTaskId == null) {
      return RobotState.movingToCharger;
    }
    if (robot.carriedCargoId != null) {
      return RobotState.movingToDestination;
    }
    if (robot.currentTaskId != null) {
      return RobotState.movingToPickup;
    }
    if (robot.state == RobotState.returningToBase ||
        robot.state == RobotState.waitingForPath) {
      return RobotState.returningToBase;
    }
    return RobotState.idle;
  }

  bool _isReadyToStartChargingAtDock(Robot robot) {
    return robot.state == RobotState.movingToCharger &&
        robot.assignedChargerId != null &&
        robot.route.isEmpty;
  }

  double _routeEnergyCost({
    required GridPoint start,
    required List<GridPoint> path,
    required bool loaded,
    required ScenarioConfig config,
  }) {
    var total = 0.0;
    var from = start;
    for (final to in path) {
      total += _movementCost(
        from: from,
        to: to,
        loaded: loaded,
        config: config,
      );
      from = to;
    }
    return total;
  }

  double _movementCost({
    required GridPoint from,
    required GridPoint to,
    required bool loaded,
    required ScenarioConfig config,
  }) {
    final diagonal = (from.x - to.x).abs() == 1 && (from.y - to.y).abs() == 1;
    final base = diagonal ? config.energy.diagonalMoveCost : config.energy.moveCost;
    return loaded ? base * config.energy.loadedMoveMultiplier : base;
  }

  double _drain(double battery, double amount) {
    return max(0, battery - amount);
  }

  double _withTrafficReserve(double energy) {
    return energy * _trafficEnergyReserveMultiplier;
  }

  bool _countsAsEnergyRejection(_TaskPlanRejection rejection) {
    return rejection == _TaskPlanRejection.needsChargeReserve ||
        rejection == _TaskPlanRejection.noReachableChargerAfterDropoff;
  }

  String _taskPlanRejectionMessage(_TaskPlanRejection rejection) {
    return switch (rejection) {
      _TaskPlanRejection.noPathToPickup => 'No route to pickup',
      _TaskPlanRejection.noPathToDropoff => 'No route to dropoff',
      _TaskPlanRejection.noReachableChargerAfterDropoff =>
        'No reachable charger after delivery',
      _TaskPlanRejection.needsChargeReserve =>
        'Needs charge reserve before assignment',
    };
  }

  SimulationMetrics _mergeMetrics(
    SimulationMetrics base,
    SimulationMetrics delta,
  ) {
    return base.copyWith(
      completedCargoItems:
          base.completedCargoItems + delta.completedCargoItems,
      completedTransportTasks:
          base.completedTransportTasks + delta.completedTransportTasks,
      totalTaskWaitingTicks:
          base.totalTaskWaitingTicks + delta.totalTaskWaitingTicks,
      totalCargoCompletionTicks:
          base.totalCargoCompletionTicks + delta.totalCargoCompletionTicks,
      totalTravelledDistance:
          base.totalTravelledDistance + delta.totalTravelledDistance,
      loadedTravelledDistance:
          base.loadedTravelledDistance + delta.loadedTravelledDistance,
      emptyTravelledDistance:
          base.emptyTravelledDistance + delta.emptyTravelledDistance,
      totalEnergyConsumed:
          base.totalEnergyConsumed + delta.totalEnergyConsumed,
      robotIdleTicks: base.robotIdleTicks + delta.robotIdleTicks,
      robotMovingTicks: base.robotMovingTicks + delta.robotMovingTicks,
      robotChargingTicks: base.robotChargingTicks + delta.robotChargingTicks,
      chargerOccupiedTicks:
          base.chargerOccupiedTicks + delta.chargerOccupiedTicks,
      chargerQueueTicks: base.chargerQueueTicks + delta.chargerQueueTicks,
      energyRejectedTasks:
          base.energyRejectedTasks + delta.energyRejectedTasks,
      routeConflictCount:
          base.routeConflictCount + delta.routeConflictCount,
      routeReplanningCount:
          base.routeReplanningCount + delta.routeReplanningCount,
      urgentCargoCompleted:
          base.urgentCargoCompleted + delta.urgentCargoCompleted,
      urgentCargoDelayed:
          base.urgentCargoDelayed + delta.urgentCargoDelayed,
      emergencyBatteryFailures:
          base.emergencyBatteryFailures + delta.emergencyBatteryFailures,
    );
  }
}

class _TrafficReservationPlanner {
  _TrafficReservationPlanner({
    required this.layout,
    required this.tick,
    required this.robots,
    required List<TransportTask> tasks,
    required this.destinations,
    required this.allowDiagonal,
  }) : _tasksById = {for (final task in tasks) task.id: task};

  static const _horizon = 6;
  static const _waitCost = 0.75;
  static const _routeDeviationPenalty = 2.0;

  final WarehouseLayout layout;
  final int tick;
  final List<Robot> robots;
  final Map<String, GridPoint> destinations;
  final bool allowDiagonal;
  final Map<String, TransportTask> _tasksById;
  final Map<_TimedPoint, String> _vertexReservations = {};
  final Map<_TimedEdge, String> _edgeReservations = {};
  final Set<GridPoint> _unplannedActivePositions = {};

  _TrafficReservationPlan plan() {
    final approvedMoves = <String, GridPoint>{};
    final remainingRoutes = <String, List<GridPoint>>{};
    final waitingRobotIds = <String>{};
    final nextReservations = <GridPoint, String>{};
    final events = <SimulationEvent>[];
    var conflictCount = 0;
    final active = <Robot>[];
    final pressureCells = <GridPoint>{};
    final occupied = {
      for (final robot in robots) robot.position: robot.id,
    };

    for (final robot in robots) {
      if (!_hasPrimaryDestination(robot)) {
        continue;
      }
      void addPressure(GridPoint point) {
        if (point != robot.position) {
          pressureCells.add(point);
        }
      }

      for (final point in robot.route.take(_horizon)) {
        addPressure(point);
      }
      final preferred = _preferredNext(robot);
      if (preferred != null) {
        addPressure(preferred);
      }
      final destination = destinations[robot.id];
      if (destination != null) {
        addPressure(destination);
      }
    }

    for (final robot in robots) {
      _reserveVertex(time: 0, point: robot.position, robotId: robot.id);
      if (_isActive(robot)) {
        active.add(robot);
        _unplannedActivePositions.add(robot.position);
      } else if (_canYieldPassive(robot) &&
          pressureCells.contains(robot.position)) {
        final escape = _escapeDestinationFor(
          robot: robot,
          occupied: occupied,
          pressureCells: pressureCells,
        );
        if (escape != null) {
          destinations[robot.id] = escape;
          active.add(robot);
          _unplannedActivePositions.add(robot.position);
        } else {
          _reserveHold(robot);
          nextReservations[robot.position] = robot.id;
        }
      } else {
        _reserveHold(robot);
        nextReservations[robot.position] = robot.id;
      }
    }

    for (final robot in _frontToBackOrder(active)) {
      final destination = destinations[robot.id]!;
      _unplannedActivePositions.remove(robot.position);
      final path = _findReservedPath(robot: robot, destination: destination);
      _reservePath(robot: robot, path: path);

      final first = path.isEmpty ? robot.position : path.first;
      nextReservations[first] = robot.id;
      remainingRoutes[robot.id] = _remainingAfterFirstAction(
        path: path,
        positionAfterFirstAction: first,
      );

      if (first == robot.position) {
        waitingRobotIds.add(robot.id);
        conflictCount++;
        events.add(
          SimulationEvent(
            tick: tick,
            type: SimulationEventType.routeBlocked,
            message: '${robot.id} waits for a reserved traffic slot.',
          ),
        );
      } else {
        approvedMoves[robot.id] = first;
      }
    }

    return _TrafficReservationPlan(
      approvedMoves: approvedMoves,
      remainingRoutes: remainingRoutes,
      waitingRobotIds: waitingRobotIds,
      nextReservations: nextReservations,
      events: events,
      conflictCount: conflictCount,
    );
  }

  bool _isActive(Robot robot) {
    if (robot.state == RobotState.charging ||
        robot.state == RobotState.emergencyStop ||
        robot.trafficCooldownTicks > 0) {
      return false;
    }
    final destination = destinations[robot.id];
    return destination != null && destination != robot.position;
  }

  bool _hasPrimaryDestination(Robot robot) {
    if (robot.state == RobotState.charging ||
        robot.state == RobotState.emergencyStop ||
        robot.trafficCooldownTicks > 0) {
      return false;
    }
    return destinations.containsKey(robot.id) &&
        destinations[robot.id] != robot.position;
  }

  bool _canYieldPassive(Robot robot) {
    return robot.state != RobotState.charging &&
        robot.state != RobotState.emergencyStop &&
        robot.trafficCooldownTicks == 0 &&
        !robot.isCarryingCargo;
  }

  GridPoint? _escapeDestinationFor({
    required Robot robot,
    required Map<GridPoint, String> occupied,
    required Set<GridPoint> pressureCells,
  }) {
    final current = robot.position;
    final candidates = <GridPoint>[];

    void add(GridPoint point) {
      if (!candidates.contains(point)) {
        candidates.add(point);
      }
    }

    const cardinal = [
      GridPoint(0, -1),
      GridPoint(1, 0),
      GridPoint(0, 1),
      GridPoint(-1, 0),
    ];
    const diagonal = [
      GridPoint(1, -1),
      GridPoint(1, 1),
      GridPoint(-1, 1),
      GridPoint(-1, -1),
    ];

    for (final offset in cardinal) {
      add(GridPoint(current.x + offset.x, current.y + offset.y));
    }
    if (allowDiagonal) {
      for (final offset in diagonal) {
        add(GridPoint(current.x + offset.x, current.y + offset.y));
      }
    }

    for (final candidate in candidates) {
      if (pressureCells.contains(candidate) ||
          occupied.containsKey(candidate) ||
          layout.stationAt(candidate) != null) {
        continue;
      }
      if (_canStepStatic(from: current, to: candidate)) {
        return candidate;
      }
    }
    return null;
  }

  List<Robot> _frontToBackOrder(List<Robot> active) {
    final sorted = [...active]..sort(_comparePriority);
    final byId = {for (final robot in active) robot.id: robot};
    final positionOwner = {
      for (final robot in active) robot.position: robot.id,
    };
    final blockerByRobot = <String, String>{};
    for (final robot in active) {
      final preferred = _preferredNext(robot);
      if (preferred == null) {
        continue;
      }
      final blockerId = positionOwner[preferred];
      if (blockerId != null && blockerId != robot.id) {
        blockerByRobot[robot.id] = blockerId;
      }
    }

    final ordered = <Robot>[];
    final visited = <String>{};
    final visiting = <String>{};

    void visit(Robot robot) {
      if (visited.contains(robot.id)) {
        return;
      }
      if (visiting.contains(robot.id)) {
        return;
      }
      visiting.add(robot.id);
      final blocker = byId[blockerByRobot[robot.id]];
      if (blocker != null) {
        visit(blocker);
      }
      visiting.remove(robot.id);
      visited.add(robot.id);
      ordered.add(robot);
    }

    for (final robot in sorted) {
      visit(robot);
    }
    return ordered;
  }

  GridPoint? _preferredNext(Robot robot) {
    if (robot.route.isNotEmpty) {
      return robot.route.first;
    }
    final destination = destinations[robot.id];
    if (destination == null) {
      return null;
    }
    final dx = _axisStep(destination.x - robot.position.x);
    final dy = _axisStep(destination.y - robot.position.y);
    if (dx == 0 && dy == 0) {
      return null;
    }
    if (!allowDiagonal && dx != 0 && dy != 0) {
      return GridPoint(robot.position.x + dx, robot.position.y);
    }
    return GridPoint(robot.position.x + dx, robot.position.y + dy);
  }

  List<GridPoint> _findReservedPath({
    required Robot robot,
    required GridPoint destination,
  }) {
    final start = robot.position;
    final open = <_TrafficNode>[
      _TrafficNode(
        point: start,
        time: 0,
        g: 0,
        f: _distance(start, destination),
        path: const [],
      ),
    ];
    final bestCost = <_TimedPoint, double>{_TimedPoint(0, start): 0};
    var bestPartial = open.first;
    _TrafficNode? bestDetour;

    while (open.isNotEmpty) {
      open.sort(_compareNodes);
      final current = open.removeAt(0);
      if (_isBetterPartial(
        candidate: current,
        currentBest: bestPartial,
        destination: destination,
      )) {
        bestPartial = current;
      }
      if (current.path.isNotEmpty &&
          current.point != start &&
          (bestDetour == null || _compareNodes(current, bestDetour) < 0)) {
        bestDetour = current;
      }
      if (current.time > 0 && current.point == destination) {
        return current.path;
      }
      if (current.time >= _horizon) {
        continue;
      }

      for (final next in _candidateSteps(
        robot: robot,
        from: current.point,
        arrivalTime: current.time + 1,
      )) {
        if (!_canReserveStep(
          robot: robot,
          from: current.point,
          to: next,
          arrivalTime: current.time + 1,
        )) {
          continue;
        }
        final stepCost = _stepCost(
          robot: robot,
          from: current.point,
          to: next,
          arrivalTime: current.time + 1,
        );
        final nextG = current.g + stepCost;
        final key = _TimedPoint(current.time + 1, next);
        final existing = bestCost[key];
        if (existing != null && existing <= nextG) {
          continue;
        }
        final path = [...current.path, next];
        bestCost[key] = nextG;
        open.add(
          _TrafficNode(
            point: next,
            time: current.time + 1,
            g: nextG,
            f: nextG + _distance(next, destination),
            path: path,
          ),
        );
      }
    }

    if (bestPartial.path.isNotEmpty &&
        bestPartial.point != start &&
        _distance(bestPartial.point, destination) <
            _distance(start, destination)) {
      return bestPartial.path;
    }
    if (robot.waitingTicks >= 2 && bestDetour != null) {
      return bestDetour.path;
    }
    if (_canReserveStep(
      robot: robot,
      from: start,
      to: start,
      arrivalTime: 1,
    )) {
      return [start];
    }
    return const [];
  }

  List<GridPoint> _candidateSteps({
    required Robot robot,
    required GridPoint from,
    required int arrivalTime,
  }) {
    final candidates = <GridPoint>[];

    void add(GridPoint point) {
      if (!candidates.contains(point)) {
        candidates.add(point);
      }
    }

    final routeIndex = arrivalTime - 1;
    if (routeIndex >= 0 && routeIndex < robot.route.length) {
      add(robot.route[routeIndex]);
    }
    add(from);

    const cardinal = [
      GridPoint(0, -1),
      GridPoint(1, 0),
      GridPoint(0, 1),
      GridPoint(-1, 0),
    ];
    const diagonal = [
      GridPoint(1, -1),
      GridPoint(1, 1),
      GridPoint(-1, 1),
      GridPoint(-1, -1),
    ];

    for (final offset in cardinal) {
      add(GridPoint(from.x + offset.x, from.y + offset.y));
    }
    if (allowDiagonal) {
      for (final offset in diagonal) {
        add(GridPoint(from.x + offset.x, from.y + offset.y));
      }
    }
    return candidates;
  }

  bool _canReserveStep({
    required Robot robot,
    required GridPoint from,
    required GridPoint to,
    required int arrivalTime,
  }) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    if (!_canStepStatic(from: from, to: to)) {
      return false;
    }
    if (to != robot.position && _unplannedActivePositions.contains(to)) {
      return false;
    }
    final vertexOwner = _vertexReservations[_TimedPoint(arrivalTime, to)];
    if (vertexOwner != null && vertexOwner != robot.id) {
      return false;
    }
    final swapOwner = _edgeReservations[_TimedEdge(arrivalTime, to, from)];
    if (swapOwner != null && swapOwner != robot.id) {
      return false;
    }
    if (dx.abs() == 1 && dy.abs() == 1) {
      if (!allowDiagonal) {
        return false;
      }
      final sideA = GridPoint(from.x + dx, from.y);
      final sideB = GridPoint(from.x, from.y + dy);
      for (final side in [sideA, sideB]) {
        if (!_canEnterStatic(side)) {
          return false;
        }
        final sideOwner =
            _vertexReservations[_TimedPoint(arrivalTime, side)];
        if (sideOwner != null && sideOwner != robot.id) {
          return false;
        }
      }
    }
    return true;
  }

  bool _canStepStatic({
    required GridPoint from,
    required GridPoint to,
  }) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    if (dx.abs() > 1 || dy.abs() > 1) {
      return false;
    }
    if (!_canEnterStatic(to)) {
      return false;
    }
    if (dx.abs() == 1 && dy.abs() == 1) {
      if (!allowDiagonal) {
        return false;
      }
      final sideA = GridPoint(from.x + dx, from.y);
      final sideB = GridPoint(from.x, from.y + dy);
      return _canEnterStatic(sideA) && _canEnterStatic(sideB);
    }
    return true;
  }

  void _reservePath({
    required Robot robot,
    required List<GridPoint> path,
  }) {
    var from = robot.position;
    var current = robot.position;
    for (var time = 1; time <= _horizon; time++) {
      final to = time <= path.length ? path[time - 1] : current;
      _reserveVertex(time: time, point: to, robotId: robot.id);
      _edgeReservations[_TimedEdge(time, from, to)] = robot.id;
      from = to;
      current = to;
    }
  }

  void _reserveHold(Robot robot) {
    for (var time = 1; time <= _horizon; time++) {
      _reserveVertex(time: time, point: robot.position, robotId: robot.id);
      _edgeReservations[_TimedEdge(time, robot.position, robot.position)] =
          robot.id;
    }
  }

  void _reserveVertex({
    required int time,
    required GridPoint point,
    required String robotId,
  }) {
    _vertexReservations[_TimedPoint(time, point)] = robotId;
  }

  List<GridPoint> _remainingAfterFirstAction({
    required List<GridPoint> path,
    required GridPoint positionAfterFirstAction,
  }) {
    final remaining = <GridPoint>[];
    var last = positionAfterFirstAction;
    for (final point in path.skip(1)) {
      if (point == last) {
        continue;
      }
      remaining.add(point);
      last = point;
    }
    return remaining;
  }

  bool _canEnterStatic(GridPoint point) {
    return layout.isInside(point) && !layout.isBlocked(point);
  }

  double _stepCost({
    required Robot robot,
    required GridPoint from,
    required GridPoint to,
    required int arrivalTime,
  }) {
    if (from == to) {
      return _waitCost;
    }
    final diagonal = (from.x - to.x).abs() == 1 && (from.y - to.y).abs() == 1;
    var cost = diagonal ? sqrt2 : 1.0;
    final routeIndex = arrivalTime - 1;
    if (routeIndex >= 0 &&
        routeIndex < robot.route.length &&
        robot.route[routeIndex] != to) {
      cost += _routeDeviationPenalty;
    }
    return cost;
  }

  double _distance(GridPoint from, GridPoint to) {
    if (allowDiagonal) {
      return from.octileDistance(to);
    }
    return from.manhattanDistance(to).toDouble();
  }

  bool _isBetterPartial({
    required _TrafficNode candidate,
    required _TrafficNode currentBest,
    required GridPoint destination,
  }) {
    final candidateDistance = _distance(candidate.point, destination);
    final bestDistance = _distance(currentBest.point, destination);
    if (candidateDistance != bestDistance) {
      return candidateDistance < bestDistance;
    }
    if (candidate.g != currentBest.g) {
      return candidate.g < currentBest.g;
    }
    if (candidate.time != currentBest.time) {
      return candidate.time < currentBest.time;
    }
    final x = candidate.point.x.compareTo(currentBest.point.x);
    if (x != 0) {
      return x < 0;
    }
    return candidate.point.y < currentBest.point.y;
  }

  int _compareNodes(_TrafficNode a, _TrafficNode b) {
    final f = a.f.compareTo(b.f);
    if (f != 0) {
      return f;
    }
    final g = a.g.compareTo(b.g);
    if (g != 0) {
      return g;
    }
    final time = a.time.compareTo(b.time);
    if (time != 0) {
      return time;
    }
    final x = a.point.x.compareTo(b.point.x);
    if (x != 0) {
      return x;
    }
    return a.point.y.compareTo(b.point.y);
  }

  int _comparePriority(Robot a, Robot b) {
    final loaded = (b.isCarryingCargo ? 1 : 0) - (a.isCarryingCargo ? 1 : 0);
    if (loaded != 0) {
      return loaded;
    }

    final charging = (b.assignedChargerId != null ? 1 : 0) -
        (a.assignedChargerId != null ? 1 : 0);
    if (charging != 0) {
      return charging;
    }

    final aTask = a.currentTaskId == null ? null : _tasksById[a.currentTaskId];
    final bTask = b.currentTaskId == null ? null : _tasksById[b.currentTaskId];
    final urgent =
        _priorityRank(bTask?.priority) - _priorityRank(aTask?.priority);
    if (urgent != 0) {
      return urgent;
    }

    final waited = b.waitingTicks.compareTo(a.waitingTicks);
    if (waited != 0) {
      return waited;
    }

    final assigned = (b.currentTaskId != null ? 1 : 0) -
        (a.currentTaskId != null ? 1 : 0);
    if (assigned != 0) {
      return assigned;
    }

    return a.id.compareTo(b.id);
  }

  int _priorityRank(CargoPriority? priority) {
    return priority == CargoPriority.urgent ? 2 : 1;
  }

  int _axisStep(int value) {
    if (value == 0) {
      return 0;
    }
    return value > 0 ? 1 : -1;
  }
}

class _TrafficReservationPlan {
  const _TrafficReservationPlan({
    required this.approvedMoves,
    required this.remainingRoutes,
    required this.waitingRobotIds,
    required this.nextReservations,
    required this.events,
    required this.conflictCount,
  });

  final Map<String, GridPoint> approvedMoves;
  final Map<String, List<GridPoint>> remainingRoutes;
  final Set<String> waitingRobotIds;
  final Map<GridPoint, String> nextReservations;
  final List<SimulationEvent> events;
  final int conflictCount;
}

class _TrafficNode {
  const _TrafficNode({
    required this.point,
    required this.time,
    required this.g,
    required this.f,
    required this.path,
  });

  final GridPoint point;
  final int time;
  final double g;
  final double f;
  final List<GridPoint> path;
}

class _TimedPoint {
  const _TimedPoint(this.time, this.point);

  final int time;
  final GridPoint point;

  @override
  bool operator ==(Object other) {
    return other is _TimedPoint &&
        other.time == time &&
        other.point == point;
  }

  @override
  int get hashCode => Object.hash(time, point);
}

class _TimedEdge {
  const _TimedEdge(this.time, this.from, this.to);

  final int time;
  final GridPoint from;
  final GridPoint to;

  @override
  bool operator ==(Object other) {
    return other is _TimedEdge &&
        other.time == time &&
        other.from == from &&
        other.to == to;
  }

  @override
  int get hashCode => Object.hash(time, from, to);
}

class _CargoArrivalResult {
  const _CargoArrivalResult({
    required this.items,
    required this.tasks,
    required this.events,
    required this.stationQueues,
  });

  final List<CargoItem> items;
  final List<TransportTask> tasks;
  final List<SimulationEvent> events;
  final Map<String, List<String>> stationQueues;

  factory _CargoArrivalResult.empty() {
    return const _CargoArrivalResult(
      items: [],
      tasks: [],
      events: [],
      stationQueues: {},
    );
  }
}

class _StationProcessResult {
  const _StationProcessResult({
    required this.cargo,
    required this.tasks,
    required this.events,
    required this.metricsDelta,
  });

  final List<CargoItem> cargo;
  final List<TransportTask> tasks;
  final List<SimulationEvent> events;
  final SimulationMetrics metricsDelta;
}

class _DispatchResult {
  const _DispatchResult({
    required this.robots,
    required this.tasks,
    required this.metrics,
    required this.events,
  });

  final List<Robot> robots;
  final List<TransportTask> tasks;
  final SimulationMetrics metrics;
  final List<SimulationEvent> events;
}

class _RouteResult {
  const _RouteResult({
    required this.robots,
    required this.events,
    required this.metricsDelta,
  });

  final List<Robot> robots;
  final List<SimulationEvent> events;
  final SimulationMetrics metricsDelta;
}

class _MovementResult {
  const _MovementResult({
    required this.robots,
    required this.tasks,
    required this.cargo,
    required this.metrics,
    required this.events,
    required this.reservations,
  });

  final List<Robot> robots;
  final List<TransportTask> tasks;
  final List<CargoItem> cargo;
  final SimulationMetrics metrics;
  final List<SimulationEvent> events;
  final Map<GridPoint, String> reservations;
}

class _ArrivalInteraction {
  const _ArrivalInteraction({
    required this.robot,
    required this.tasks,
    required this.cargo,
    required this.metrics,
    required this.events,
  });

  final Robot robot;
  final List<TransportTask> tasks;
  final List<CargoItem> cargo;
  final SimulationMetrics metrics;
  final List<SimulationEvent> events;
}

enum _TaskPlanRejection {
  noPathToPickup,
  noPathToDropoff,
  noReachableChargerAfterDropoff,
  needsChargeReserve,
}

class _TaskScore {
  const _TaskScore.plan(this.plan) : rejection = null;

  const _TaskScore.rejected(this.rejection) : plan = null;

  final _TaskPlan? plan;
  final _TaskPlanRejection? rejection;
}

class _TaskPlan {
  const _TaskPlan({
    required this.task,
    required this.pathToPickup,
    required this.score,
  });

  final TransportTask task;
  final List<GridPoint> pathToPickup;
  final double score;
}

class _ChargerPlan {
  const _ChargerPlan({
    required this.station,
    required this.dock,
    required this.path,
    required this.cost,
  });

  final WarehouseStation station;
  final GridPoint dock;
  final List<GridPoint> path;
  final double cost;
}

class _StorageTarget {
  const _StorageTarget({
    required this.id,
    required this.accessPoint,
  });

  final String id;
  final GridPoint accessPoint;
}

class _ShelfSlotPlan {
  const _ShelfSlotPlan({
    required this.slot,
    required this.cost,
  });

  final ShelfStorageSlot slot;
  final double cost;
}

class _StationPlan {
  const _StationPlan({
    required this.station,
    required this.cost,
  });

  final WarehouseStation station;
  final double cost;
}
