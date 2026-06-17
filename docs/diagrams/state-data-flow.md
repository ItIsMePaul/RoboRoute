# State Data Flow Diagram

```mermaid
flowchart LR
    User["User"]
    Screen["Current screen widget"]
    Controller["RoboRouteController"]
    Engine["SimulationEngine"]
    Generator["ScenarioGenerator"]
    Persistence["LocalPersistenceService"]
    SimState["SimulationState"]
    SavedRuns["List<SavedRun>"]
    Renderer["WarehouseMap / Painter"]

    User --> Screen
    Screen -->|"commands"| Controller
    Controller -->|"generate/build"| Generator
    Controller -->|"advance/reset"| Engine
    Controller -->|"save/load/export"| Persistence
    Generator -->|"WarehouseScenario"| Controller
    Engine -->|"new SimulationState"| SimState
    Persistence -->|"saved runs"| SavedRuns
    SimState --> Controller
    SavedRuns --> Controller
    Controller -->|"notifyListeners"| Screen
    Screen --> Renderer
    Renderer -->|"robot selected"| Screen
    Screen -->|"selectRobot"| Controller
```

## Explanation

The controller is the global state bridge. Screens call controller methods; the controller replaces state and notifies listeners; the app shell rebuilds through `AnimatedBuilder`.

## Referenced Implementation Files

- [`../../lib/app/robo_route_controller.dart`](../../lib/app/robo_route_controller.dart)
- [`../../lib/app/robo_route_app.dart`](../../lib/app/robo_route_app.dart)
- [`../../lib/features/renderer/warehouse_map.dart`](../../lib/features/renderer/warehouse_map.dart)

## Key Assumptions

- There are no current Riverpod providers.
- Feature screens receive the controller by constructor.

## Important Edge Cases

- Scenario Builder local draft state is not shown here because it exists before controller submission.
- Dashboard UI-only state does not live in `SimulationState`.
