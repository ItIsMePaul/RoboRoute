# RoboRoute

RoboRoute is an offline Flutter desktop simulator for autonomous warehouse robot fleets. It models a warehouse grid with robots, shelves, stations, chargers, cargo tasks, route planning, traffic reservations, battery usage, event logging, and saved run comparison.

The project currently targets Windows, macOS, and Linux desktop shells.

## Features

- Manual warehouse scenario editor with shelves, obstacles, inbound, packing, outbound, chargers, and robot bases.
- Seeded scenario generation with small, medium, and large presets.
- Deterministic tick-based simulation state updates.
- Robot task assignment with priority, waiting-time, distance, and energy scoring.
- Cargo workflows for standard, urgent, and storage-only cargo.
- Shelf storage slots derived from shelf access cells.
- A* grid pathfinding with optional diagonal movement and no corner cutting.
- Six-tick traffic reservation planner with vertex reservations, edge reservations, wait actions, conflict counting, and replanning.
- Battery consumption, safety reserve checks, charger assignment, opportunistic top-up, and emergency stop handling.
- Operations dashboard with interactive warehouse map, overlays, event log, run summary, and robot inspector.
- Local run history, selected-run comparison, scenario JSON export/import, saved-run JSON, and comparison CSV export.

## Screenshots

### Operations Dashboard

![RoboRoute Operations Dashboard](docs/images/dashboard.png)

### Scenario Builder

![RoboRoute Scenario Builder](docs/images/scenario-builder.png)

### Run Comparison

![RoboRoute Run Comparison](docs/images/run-comparison.png)

## Technology Stack

- Flutter desktop UI.
- Pure Dart simulation, scenario, pathfinding, and model logic.
- `ChangeNotifier` controller state observed by `AnimatedBuilder`.
- SQLite via `sqlite3` for saved run metadata.
- JSON serialization implemented manually in model classes.
- Local file export using Dart `File` APIs.

Dependencies are listed in [`pubspec.yaml`](pubspec.yaml).

## Architecture

RoboRoute uses a feature-first source layout under [`lib/features/`](lib/features). The main application shell owns one [`RoboRouteController`](lib/app/robo_route_controller.dart), which owns the current scenario, simulation state, saved runs, selected section, and persistence service.

The simulation engine in [`lib/features/simulation/simulation_engine.dart`](lib/features/simulation/simulation_engine.dart) is pure Dart and does not import Flutter. Flutter widgets render state and send commands back through the controller.

```text
Flutter UI
  -> RoboRouteController
      -> ScenarioGenerator
      -> SimulationEngine
          -> Pathfinder
          -> traffic reservation planner
      -> LocalPersistenceService
```

## Quick Start

```bash
flutter pub get
flutter run -d windows
```

Use `-d macos` or `-d linux` on those platforms when the local Flutter desktop toolchain is configured.

## Basic Workflow

1. Open the app.
2. Use **Scenarios** to create or edit a warehouse map.
3. Validate the scenario.
4. Run the scenario to open the Operations Dashboard.
5. Start, pause, step, inspect robots, and view map overlays.
6. Save a completed run.
7. Select saved runs in Run History.
8. Compare selected runs in Run Comparison.

## Project Structure

```text
lib/
  app/                  application shell, theme, controller
  features/
    scenarios/          scenario models, generator, manual editor
    simulation/         tick engine and traffic reservation planner
    pathfinding/        grid A* pathfinder
    renderer/           warehouse map rendering
    dashboard/          operations dashboard UI
    run_history/        saved run list and display helpers
    comparison/         selected run comparison UI
    persistence/        local SQLite, JSON, and CSV export
    analytics/          metric presentation helpers
    cargo/              cargo workflow helper
    robots/             robot selectors
    stations/           station selectors
    settings/           settings screen
  shared/widgets/       reusable panel and metric widgets
```

See [`docs/project-structure.md`](docs/project-structure.md) for the full structure notes.

## Detailed Documentation

- [Documentation index](docs/README.md)
- [Getting started](docs/getting-started.md)
- [Project structure](docs/project-structure.md)
- [Codebase reference](docs/codebase-reference.md)
- [Architecture](docs/architecture.md)
- [Simulation engine](docs/simulation-engine.md)
- [Pathfinding](docs/pathfinding.md)
- [Scenario Builder](docs/scenario-builder.md)
- [Operations Dashboard](docs/operations-dashboard.md)
- [State management](docs/state-management.md)
- [Data models](docs/data-models.md)
- [Import/export](docs/import-export.md)
- [Testing](docs/testing.md)
- [Extending the project](docs/extending-the-project.md)
- [Known limitations](docs/known-limitations.md)

## Testing

```bash
flutter analyze
flutter test
```

The current test file is [`test/features/scenarios/scenario_generator_test.dart`](test/features/scenarios/scenario_generator_test.dart). It covers deterministic generation, pathfinding corner-cut prevention, traffic reservations, charger routing, shelf storage, and selected simulation edge cases.

## Current Status

RoboRoute is a portfolio-quality prototype with working desktop UI, scenario editing, simulation, rendering, local persistence, and comparison screens. The codebase is still evolving and has several prototype-era limitations documented in [Known limitations](docs/known-limitations.md).

## Future Improvements

- More focused unit tests for each engine subsystem.
- Broader scenario import validation and schema migration support.
- More detailed charting for saved run comparison.
- Separate engine subsystems if `simulation_engine.dart` continues to grow.
- Documented screenshot assets for GitHub.
- More saved-run metadata, including map size and run status.

## License

No license file is currently present. Add a `LICENSE` file before publishing if you want to define reuse terms.
