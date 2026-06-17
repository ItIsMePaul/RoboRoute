# Simulation Engine

Implemented in [`../lib/features/simulation/simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart).

## Purpose

`SimulationEngine` converts a `WarehouseScenario` into an initial `SimulationState` and advances that state by one deterministic tick at a time.

The file is pure Dart. It imports `dart:math`, `Pathfinder`, scenario models, and `SeededRandom`; it does not import Flutter.

## Initial State

`initialState(WarehouseScenario scenario)` creates:

- one `StationRuntime` per station;
- initial cargo at the first inbound station;
- transport tasks for initial cargo when a next target can be found;
- station queue entries for cargo without an initial task;
- tick `0`;
- initial robot list from the scenario;
- a "Scenario generated and ready" event;
- empty metrics and reservations;
- `isRunning: false`.

## Real Tick Sequence

`advance(SimulationState state)` performs this sequence:

1. Return stopped state if simulation duration has been reached.
2. Increment tick.
3. Copy robots, cargo, tasks, station states, events, and metrics.
4. Create a seeded random source from `seed + tick * 7919`.
5. Create dynamic cargo and initial tasks through `_createDynamicCargo`.
6. Append new cargo, tasks, queue entries, and events.
7. Process station queues through `_processStations`.
8. Dispatch tasks and charger routes through `_dispatchTasks`.
9. Plan missing normal routes through `_ensureRoutes`.
10. Plan traffic reservations and move robots through `_moveRobots`.
11. Cap event history to the latest 160 events.
12. Return a copied `SimulationState` with updated values and next-tick reservations.

## Cargo Creation

Dynamic cargo is created when:

- `tick % cargoArrivalInterval == 0`; or
- active workload is below `max(initialCargoCount, robotCount * 2)`.

The engine limits arrivals per tick to roughly half the robot count, minimum one.

Cargo is created with:

- seeded priority;
- workflow;
- waiting status;
- current station at first inbound station.

## Station Processing

`_processStations` updates station queues and processing timers. Completed station processing either completes cargo or creates the next transport task.

Station queue runtime is stored in `StationRuntime`.

## Task Dispatch

`_dispatchTasks` considers robots that are available or waiting for a charger. It first routes low-battery and waiting-for-charger robots to chargers. For normal work, it scores waiting tasks with `_scoreTask`.

Task scoring rejects plans when:

- no path to pickup exists;
- no path to drop-off exists;
- no reachable charger exists after delivery;
- the robot lacks enough battery for route, actions, safety reserve, and charger reserve.

Successful task scoring uses:

```text
score = priorityWeight + waitingWeight - distancePenalty
```

Current values:

- urgent priority weight: `650`;
- standard priority weight: `280`;
- waiting weight: `(tick - createdTick) * 4`;
- distance penalty: `(toPickup.cost + toDropoff.cost) * 8`.

## Route Planning

`_ensureRoutes` plans a normal path when a robot has a destination and no route. It uses `Pathfinder.findPath`.

Destinations come from:

- task pickup;
- task drop-off;
- assigned charger dock;
- parking base for idle robots.

## Movement and Traffic Planning

`_moveRobots` delegates next-cell approval to `_TrafficReservationPlanner`, then applies:

- movement cost;
- wait cost;
- route updates;
- metrics;
- emergency stops;
- arrival interactions.

The movement result exposes only next-tick reservations on `SimulationState.reservations` for overlay rendering.

## Pickup, Drop-off, and Cargo Lifecycle

`_handleArrival` handles:

- starting charging at a charger dock;
- picking up cargo at task pickup;
- delivering cargo to stations or shelf slots;
- completing tasks;
- creating next workflow tasks;
- updating completed cargo metrics;
- freeing robot task/cargo references.

## Charging

Charging behavior includes:

- low-battery routing to charger;
- waiting for charger when no route is currently available;
- opportunistic top-up for free robots below `opportunisticChargeThreshold`;
- `chargeRate` battery gain per tick;
- completion at `energyCapacity`;
- charger occupancy and queue metrics.

## Battery and Emergency Stops

Movement drains `moveCost`, `diagonalMoveCost`, and `loadedMoveMultiplier` according to movement type. Waiting drains `waitCost`.

If a robot cannot pay the next move or wait cost, or cannot reach a charger after completing work, it enters `RobotState.emergencyStop` and increments `emergencyBatteryFailures`.

## Metrics

Metrics are accumulated with `_mergeMetrics`. The engine updates:

- completed cargo and tasks;
- cargo completion ticks;
- travel distance;
- energy use;
- robot idle/moving/charging ticks;
- charger queue and occupied ticks;
- energy rejected tasks;
- route conflicts and replans;
- emergency battery failures.

## Simulation Loop Diagram

```mermaid
flowchart TD
    Start["advance(state)"]
    Duration{"Duration reached?"}
    Tick["tick = state.tick + 1"]
    Cargo["Create dynamic cargo and tasks"]
    Stations["Process station queues"]
    Dispatch["Dispatch tasks or charger routes"]
    Routes["Ensure missing routes"]
    Traffic["Plan traffic reservations"]
    Move["Move, wait, charge, or emergency stop robots"]
    Arrival["Handle pickup, drop-off, next tasks, charging start"]
    Cap["Cap event history to 160"]
    Return["Return copied SimulationState"]

    Start --> Duration
    Duration -->|"Yes"| Return
    Duration -->|"No"| Tick
    Tick --> Cargo
    Cargo --> Stations
    Stations --> Dispatch
    Dispatch --> Routes
    Routes --> Traffic
    Traffic --> Move
    Move --> Arrival
    Arrival --> Cap
    Cap --> Return
```

## Key Edge Cases

- A robot at a charger dock with exactly zero battery can enter charging.
- Task assignment reserves energy for reaching a charger after delivery.
- Free robots can return to base or top up at chargers.
- Reservation conflicts cause waiting and conflict metrics.
- The event list is intentionally capped.
