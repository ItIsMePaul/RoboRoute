# Extending the Project

RoboRoute does not currently expose a formal plugin API. These notes describe the files typically involved in common extensions.

## Add a New Warehouse Object

Likely files:

- [`../lib/features/scenarios/scenario_models.dart`](../lib/features/scenarios/scenario_models.dart)
- [`../lib/features/scenarios/warehouse_map_editor.dart`](../lib/features/scenarios/warehouse_map_editor.dart)
- [`../lib/features/renderer/warehouse_map.dart`](../lib/features/renderer/warehouse_map.dart)
- [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)
- tests under `test/`.

Steps:

1. Add model representation and serialization.
2. Decide whether the object blocks movement.
3. Add editor tool and paint behavior.
4. Add renderer drawing or texture.
5. Add validation rules.
6. Add pathfinding/simulation logic if it affects traversal.

## Add a New Robot State

Likely files:

- `scenario_models.dart`;
- `simulation_engine.dart`;
- `warehouse_map.dart`;
- `dashboard_screen.dart`;
- tests.

Steps:

1. Add enum value to `RobotState`.
2. Update engine transitions.
3. Update movement/charging/task conditions.
4. Update renderer colors and inspector labels.
5. Add tests for transitions.

## Add a New Pathfinding Heuristic

Likely files:

- [`../lib/features/pathfinding/pathfinder.dart`](../lib/features/pathfinding/pathfinder.dart);
- [`../lib/features/simulation/simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart) if traffic planning should also change.

Steps:

1. Add heuristic selection without breaking existing default behavior.
2. Preserve no-corner-cut logic.
3. Test found/not-found paths and deterministic costs.

## Add a New Metric

Likely files:

- `scenario_models.dart` (`SimulationMetrics`);
- `simulation_engine.dart`;
- `dashboard_screen.dart`;
- `run_history_screen.dart`;
- `comparison_screen.dart`;
- `local_persistence_service.dart` if exported.

Steps:

1. Add metric field and JSON default.
2. Increment or merge it in the engine.
3. Display it where useful.
4. Include it in saved runs/CSV if needed.
5. Add tests.

## Add an Inspector Section

Likely file:

- [`../lib/features/dashboard/dashboard_screen.dart`](../lib/features/dashboard/dashboard_screen.dart)

Steps:

1. Add section widget.
2. Read data from `SimulationState.selectedRobot`.
3. Keep UI state local to Dashboard unless it must persist globally.

## Add a Scenario Validation Rule

Likely file:

- [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)

Steps:

1. Add rule in `_validateScenario`.
2. Choose error or warning severity.
3. Add a user-facing message.
4. Add test coverage if validation becomes public or extracted.

## Add a Map Overlay

Likely files:

- `SimulationState` in `scenario_models.dart`;
- controller toggle in `robo_route_controller.dart`;
- dashboard layer toggle in `dashboard_screen.dart`;
- paint code in `warehouse_map.dart`.

Steps:

1. Add state flag.
2. Add controller method.
3. Add UI toggle.
4. Add painter branch.

## Add a Saved-Run Field

Likely files:

- `SavedRun` in `scenario_models.dart`;
- `RoboRouteController.saveCurrentRun`;
- `LocalPersistenceService.exportRunsCsv`;
- Run History/Comparison UI.

Steps:

1. Add field with JSON fallback if old saved runs should still load.
2. Populate from current scenario/simulation.
3. Update CSV export if needed.
4. Update display helpers and comparisons.

## Good Extension Practice

- Keep simulation behavior in pure Dart files.
- Keep renderers as state consumers.
- Prefer deterministic tests for seeded behavior.
- Add migration/default handling for any saved JSON changes.
