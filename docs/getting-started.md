# Getting Started

## Prerequisites

- Flutter SDK with desktop support enabled.
- A desktop target toolchain for Windows, macOS, or Linux.
- Git.

The Dart SDK constraint is defined in [`../pubspec.yaml`](../pubspec.yaml):

```yaml
sdk: ">=3.8.0 <4.0.0"
```

## Clone and Install

```bash
git clone <repository-url>
cd RoboRoute
flutter pub get
```

## Run

```bash
flutter run -d windows
```

Use `macos` or `linux` as the device name on those platforms when configured.

## Test and Analyze

```bash
flutter analyze
flutter test
```

The current test file is [`../test/features/scenarios/scenario_generator_test.dart`](../test/features/scenarios/scenario_generator_test.dart).

## Create a Warehouse

1. Open **Scenarios** in the sidebar.
2. Use **New** to choose a blank or basic template.
3. Edit grid width, grid height, robot count, energy values, and demand values.
4. Place map objects using the editor tools:
   - shelf;
   - obstacle;
   - inbound;
   - packing;
   - outbound;
   - charger;
   - robot base.
5. Press **Validate** to show blocking issues and warnings.
6. Press **Run Scenario** when the draft is valid.

The Scenario Builder implementation is in [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart) and [`../lib/features/scenarios/warehouse_map_editor.dart`](../lib/features/scenarios/warehouse_map_editor.dart).

## Start a Simulation

The Dashboard opens after running a scenario. Use:

- **Start** to begin timer-driven ticks.
- **Pause** to stop the periodic timer.
- **Step** to advance one tick when paused.
- **Reset** to recreate the initial simulation state for the current scenario.
- **Inspector** to show or hide selected robot details.

Dashboard controls call methods on [`RoboRouteController`](../lib/app/robo_route_controller.dart), which delegates simulation ticks to [`SimulationEngine`](../lib/features/simulation/simulation_engine.dart).

## Save and Compare Runs

1. Run or step the simulation.
2. Save a run from the Dashboard once metrics exist, or from Run History using **Save Current Run**.
3. Open **Run History**.
4. Select 2 to 4 completed runs.
5. Press **Compare**.

Saved runs are stored through [`LocalPersistenceService`](../lib/features/persistence/local_persistence_service.dart) in `.roboroute_data/`.
