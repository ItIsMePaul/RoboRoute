# Project Structure

RoboRoute is organized by app area and feature. The current codebase does not have a generated routing layer or Riverpod provider graph; it uses a single controller watched by Flutter widgets.

## Simplified Tree

```text
.
|-- assets/
|   |-- branding/
|   `-- texture_atlases/
|       `-- source_tiles/
|-- lib/
|   |-- main.dart
|   |-- app/
|   |   |-- app_theme.dart
|   |   |-- robo_route_app.dart
|   |   `-- robo_route_controller.dart
|   |-- features/
|   |   |-- analytics/
|   |   |-- cargo/
|   |   |-- comparison/
|   |   |-- dashboard/
|   |   |-- pathfinding/
|   |   |-- persistence/
|   |   |-- renderer/
|   |   |-- robots/
|   |   |-- run_history/
|   |   |-- scenarios/
|   |   |-- settings/
|   |   |-- simulation/
|   |   `-- stations/
|   `-- shared/
|       `-- widgets/
|-- test/
|   `-- features/
|       `-- scenarios/
|-- linux/
|-- macos/
|-- windows/
|-- pubspec.yaml
`-- analysis_options.yaml
```

## Dependency Direction

```text
Flutter screens and widgets
  -> RoboRouteController
      -> ScenarioGenerator
      -> SimulationEngine
          -> Pathfinder
          -> scenario models
      -> LocalPersistenceService
  -> shared widgets
```

The intended direction is UI -> controller -> pure Dart domain/services. The simulation engine and pathfinder depend on scenario models and do not import Flutter.

## Directory Notes

### `lib/app/`

Application shell, navigation, theme, and controller.

Belongs here:

- app startup UI;
- sidebar navigation;
- shared controller ownership;
- app-wide theme.

Should not belong here:

- simulation algorithms;
- map editing algorithms;
- persistence schema details.

### `lib/features/scenarios/`

Scenario data models, seeded generation, manual templates, Scenario Builder UI, and map editor UI.

This directory defines most of the domain model types in [`scenario_models.dart`](../lib/features/scenarios/scenario_models.dart). It is used by nearly every other feature.

### `lib/features/simulation/`

Tick engine, robot movement, cargo arrivals, station processing, task dispatching, battery logic, metrics merging, and traffic reservation planning.

This is the heaviest domain file in the current codebase.

### `lib/features/pathfinding/`

Reusable grid A* implementation used by scenario generation and simulation route planning.

### `lib/features/renderer/`

Warehouse map display. It consumes `SimulationState`, loads texture assets, and paints the map. It should not create simulation behavior.

### `lib/features/dashboard/`

Operations Dashboard screen and its panels. It owns local UI state such as inspector visibility, focus mode, collapsed panels, and map viewport transform.

### `lib/features/run_history/`

Saved-run list, run display helpers, filters, selection state, and selected run detail panel.

### `lib/features/comparison/`

Run comparison UI. It reads selected run IDs from the controller and displays winner summaries, metric bars, configuration differences, and metric tables.

### `lib/features/persistence/`

Local storage service using `.roboroute_data/`, SQLite, JSON files, and CSV export.

### `lib/features/analytics/`, `cargo/`, `robots/`, `stations/`

Small helper classes. Some logic from these conceptual areas is still implemented directly in `SimulationEngine`.

### `lib/shared/widgets/`

Reusable UI panels and metric tiles.

### `assets/`

Declared Flutter assets:

- transparent RoboRoute logo mark;
- final warehouse source tiles used by `WarehouseTextureSet`.

### `test/`

Current tests are concentrated in one scenario/simulation/pathfinding test file.

## Platform Directories

The `windows/`, `macos/`, and `linux/` folders are Flutter desktop platform shells. They are mostly generated boilerplate and are not documented file-by-file unless customized in the future.
