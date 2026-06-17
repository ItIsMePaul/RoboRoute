# System Overview Diagram

```mermaid
flowchart LR
    User["User"]

    subgraph UI["Flutter UI"]
        Shell["RoboRouteApp / sidebar"]
        Builder["ScenarioBuilderScreen"]
        Dashboard["DashboardScreen"]
        History["RunHistoryScreen"]
        Compare["ComparisonScreen"]
        Map["WarehouseMap"]
    end

    subgraph State["Application State"]
        Controller["RoboRouteController"]
        SimState["SimulationState"]
        Draft["Scenario Builder draft state"]
    end

    subgraph Domain["Pure Dart Domain"]
        Generator["ScenarioGenerator"]
        Engine["SimulationEngine"]
        Pathfinder["Pathfinder"]
        Traffic["TrafficReservationPlanner"]
        Models["Scenario models"]
    end

    subgraph Persistence["Local Persistence"]
        Store["LocalPersistenceService"]
        SQLite["SQLite runs table"]
        Files["JSON / CSV exports"]
    end

    User --> Shell
    Shell --> Builder
    Shell --> Dashboard
    Shell --> History
    Shell --> Compare
    Builder --> Draft
    Builder --> Controller
    Dashboard --> Controller
    Dashboard --> Map
    History --> Controller
    Compare --> Controller
    Controller --> Generator
    Controller --> Engine
    Controller --> Store
    Generator --> Models
    Engine --> Pathfinder
    Engine --> Traffic
    Engine --> SimState
    Traffic --> Models
    SimState --> Controller
    Store --> SQLite
    Store --> Files
    Controller --> UI
```

## Explanation

The Flutter UI sends commands to `RoboRouteController`. The controller owns global app state, delegates scenario creation to `ScenarioGenerator`, delegates ticks to `SimulationEngine`, and delegates storage to `LocalPersistenceService`.

`ScenarioBuilderScreen` also owns local draft state before a scenario is run. The simulation engine and pathfinder are pure Dart.

## Referenced Implementation Files

- [`../../lib/app/robo_route_app.dart`](../../lib/app/robo_route_app.dart)
- [`../../lib/app/robo_route_controller.dart`](../../lib/app/robo_route_controller.dart)
- [`../../lib/features/scenarios/scenario_builder_screen.dart`](../../lib/features/scenarios/scenario_builder_screen.dart)
- [`../../lib/features/scenarios/scenario_generator.dart`](../../lib/features/scenarios/scenario_generator.dart)
- [`../../lib/features/simulation/simulation_engine.dart`](../../lib/features/simulation/simulation_engine.dart)
- [`../../lib/features/pathfinding/pathfinder.dart`](../../lib/features/pathfinding/pathfinder.dart)
- [`../../lib/features/persistence/local_persistence_service.dart`](../../lib/features/persistence/local_persistence_service.dart)

## Key Assumptions

- One `RoboRouteController` instance exists for the app lifetime.
- There is no Riverpod provider graph in the current implementation.

## Important Edge Cases

- Scenario Builder draft edits do not update the active simulation until run/import/export actions.
- UI map rendering does not create simulation behavior.
