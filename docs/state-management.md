# State Management

## Current Approach

RoboRoute currently uses `ChangeNotifier` through [`RoboRouteController`](../lib/app/robo_route_controller.dart). The app shell watches it with `AnimatedBuilder`.

Although `flutter_riverpod` is listed in `pubspec.yaml`, no Riverpod providers are currently defined in `lib/`.

## Main State Owner

`RoboRouteController` owns:

- selected app section;
- current `ScenarioConfig`;
- current `WarehouseScenario`;
- current `SimulationState`;
- saved runs;
- selected comparison run IDs;
- last export path;
- notice text;
- simulation timer.

## UI Consumers

Screens receive the controller through constructors:

- `DashboardScreen(controller: controller)`;
- `ScenarioBuilderScreen(controller: controller)`;
- `RunHistoryScreen(controller: controller)`;
- `ComparisonScreen(controller: controller)`;
- `SettingsScreen(controller: controller)`.

## State Updates

Controller methods generally:

1. mutate or replace controller fields;
2. call service/engine methods when needed;
3. call `notifyListeners()`.

Examples:

- `start` creates a periodic timer and sets `simulation.isRunning`;
- `step` replaces `simulation` with `SimulationEngine.advance(simulation)`;
- `reset` recreates initial state;
- `toggleRoutes` copies `SimulationState`;
- `saveCurrentRun` updates `savedRuns` and persistence;
- `compareRuns` stores selected run IDs and switches navigation section.

## Scenario Builder State

Scenario Builder draft editing is local widget state, not controller state, until import/export/run actions happen.

Local state includes:

- draft config;
- draft layout;
- undo/redo;
- selected point;
- validation display flag.

## Dashboard UI State

Dashboard keeps UI-only state locally:

- inspector open/pinned;
- inspector width;
- map focus mode;
- event log collapsed;
- run summary collapsed;
- zoom percent;
- transformation controller.

Simulation truth remains in `SimulationState`.

## State/Data Flow

```mermaid
flowchart LR
    User["User input"]
    UI["Flutter screens"]
    Controller["RoboRouteController"]
    ScenarioGen["ScenarioGenerator"]
    Engine["SimulationEngine"]
    Persistence["LocalPersistenceService"]
    State["SimulationState"]
    SavedRuns["Saved runs"]

    User --> UI
    UI --> Controller
    Controller --> ScenarioGen
    Controller --> Engine
    Controller --> Persistence
    ScenarioGen --> Controller
    Engine --> State
    Persistence --> SavedRuns
    State --> Controller
    SavedRuns --> Controller
    Controller --> UI
```

## Selected Robot State

Selected robot ID is stored on `SimulationState.selectedRobotId`. The controller updates it through `selectRobot`.

`SimulationState.selectedRobot` performs lookup from the robot list.

## Metrics State

Metrics are owned by `SimulationState.metrics` and updated only by `SimulationEngine.advance`.

## Run History and Comparison State

Saved runs live in `RoboRouteController.savedRuns`.

The Run History screen owns local selection checkboxes. When the user chooses Compare, it calls `controller.compareRuns(ids)`. The controller stores IDs in `comparisonRunIds`, then switches to the comparison screen.

## Known Boundary

There is no formal provider graph, reducer, or repository abstraction. For this prototype, the single-controller model is simple; future growth may benefit from splitting long-lived app state and feature-local state more explicitly.
