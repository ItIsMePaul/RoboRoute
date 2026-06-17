# Architecture

RoboRoute is a Flutter desktop application with a pure Dart simulation core. It uses a single controller object rather than a provider tree.

Implemented in:

- [`../lib/main.dart`](../lib/main.dart)
- [`../lib/app/robo_route_app.dart`](../lib/app/robo_route_app.dart)
- [`../lib/app/robo_route_controller.dart`](../lib/app/robo_route_controller.dart)
- [`../lib/features/simulation/simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart)

## Application Startup

`main()` calls `runApp(const RoboRouteApp())`.

`RoboRouteApp` creates one `RoboRouteController` in `initState`. The controller immediately creates a manual basic warehouse scenario and loads saved runs from local persistence.

The app is rendered through `AnimatedBuilder(animation: controller)`, so controller notifications rebuild the current screen.

## Navigation

Navigation is implemented in `_SelectedSection` inside [`robo_route_app.dart`](../lib/app/robo_route_app.dart). The selected enum is `AppSection`.

Current sections:

- `dashboard`;
- `scenarios`;
- `runHistory`;
- `comparison`;
- `settings`.

There is no `go_router` route table in the current implementation.

## Scenario Editing

Scenario editing happens in [`ScenarioBuilderScreen`](../lib/features/scenarios/scenario_builder_screen.dart). The screen keeps local draft state:

- `_draftConfig`;
- `_draftLayout`;
- undo and redo stacks;
- selected grid point;
- validation visibility.

The map editing widget is [`WarehouseMapEditor`](../lib/features/scenarios/warehouse_map_editor.dart). It applies editor tools and emits a new `WarehouseLayout`.

When the user runs a valid draft, `ScenarioBuilderScreen` calls `RoboRouteController.runManualScenario`, which builds a prepared scenario and switches to the Dashboard.

## Scenario Generation

[`ScenarioGenerator`](../lib/features/scenarios/scenario_generator.dart) creates seeded layouts from `ScenarioConfig`.

Generation normalizes preset size, creates stations, parking points, shelves, temporary obstacles, shelf storage slots, and robots. It retries up to eight seeded attempts and falls back to a lower shelf density if connectivity fails.

Manual scenarios are prepared through `buildEditedScenario`, which recalculates shelf storage slots and creates robots from parking points.

## Simulation Initialization

`RoboRouteController` calls `SimulationEngine.initialState`.

Initial state creates:

- station runtime records;
- initial cargo at the first inbound station;
- initial transport tasks when a next stage can be planned;
- a tick-0 event;
- empty metrics;
- no active next-tick reservations.

## Simulation Loop

`RoboRouteController.start` creates a periodic `Timer`. Each timer callback calls `step`, which replaces `simulation` with `SimulationEngine.advance(simulation)`.

The engine advances one deterministic tick at a time:

1. stop if duration is reached;
2. create scheduled or workload-deficit cargo;
3. process station queues;
4. dispatch available robots;
5. ensure routes;
6. plan traffic reservations and move robots;
7. handle pickup, drop-off, charging, and post-work charger/base behavior;
8. cap event history and return a new `SimulationState`.

See [Simulation engine](simulation-engine.md).

## Pathfinding

[`Pathfinder`](../lib/features/pathfinding/pathfinder.dart) performs A* over `WarehouseLayout` grid cells. It uses cardinal movement cost `1`, diagonal movement cost `sqrt2`, and an octile heuristic. Diagonal movement is rejected when it would cut through blocked side cells.

The simulation engine also contains an internal six-tick space-time traffic planner. It does not replace the global route pathfinder; it approves the next movement cell and updates short-horizon reservations.

See [Pathfinding](pathfinding.md) and [Reservation flow](diagrams/reservation-flow.md).

## Robot, Cargo, and Task Updates

Robots, cargo, tasks, stations, events, and metrics all live in `SimulationState`.

The engine mutates local copies during a tick and returns an updated immutable-style state with `copyWith`. Model classes are plain Dart value objects with manual JSON methods.

Task dispatch uses route feasibility, charger reserve feasibility, priority, waiting time, and distance penalty.

## Charging

Charging is handled inside `SimulationEngine`:

- low-battery and waiting-for-charger robots try to route to a charger;
- free robots may opportunistically top up below `opportunisticChargeThreshold`;
- task assignment includes energy needed for pickup, drop-off, actions, safety reserve, and charger reachability after delivery;
- robots at a charger dock enter `charging`;
- charging adds `chargeRate` per tick until capacity.

## Metrics and Events

`SimulationMetrics` is accumulated in the engine and merged through `_mergeMetrics`. Events are appended during cargo creation, task creation, task assignment, pickup/drop-off, route blocking, route replanning, charging, and emergency stops.

The event list is capped to the latest 160 events.

## Dashboard Rendering

[`DashboardScreen`](../lib/features/dashboard/dashboard_screen.dart) renders the operations workspace and passes `SimulationState` to [`WarehouseMap`](../lib/features/renderer/warehouse_map.dart). The renderer paints the map from state and does not drive behavior.

## Persistence and Export

[`LocalPersistenceService`](../lib/features/persistence/local_persistence_service.dart) stores saved runs in `.roboroute_data/roboroute.sqlite`, writes run summaries as JSON, writes scenario exports as JSON, and writes CSV comparison exports.

Scenario import currently accepts pasted JSON in the Scenario Builder and uses `WarehouseScenario.fromJson`.

## Detailed Documents

- [Scenario Builder](scenario-builder.md)
- [Simulation engine](simulation-engine.md)
- [Pathfinding](pathfinding.md)
- [State management](state-management.md)
- [Data models](data-models.md)
- [Import/export](import-export.md)
- [Operations Dashboard](operations-dashboard.md)
