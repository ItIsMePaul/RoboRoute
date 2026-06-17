# Codebase Reference

This reference covers authored project files that define application behavior, domain logic, documentation, tests, or project configuration. It excludes generated Flutter platform boilerplate unless customized.

## Root Files

### [`README.md`](../README.md)

**Purpose:** public GitHub overview.

**Responsibilities:** describe RoboRoute, quick start, features, architecture summary, docs links, testing commands, status, limitations, and license status.

### [`pubspec.yaml`](../pubspec.yaml)

**Purpose:** Flutter package manifest.

**Responsibilities:** declares SDK range, dependencies, dev dependencies, Material usage, and Flutter asset paths.

**Notes:** some dependencies such as Riverpod, Drift, GoRouter, FL Chart, and JSON annotations are listed but not heavily used in the current code.

### [`analysis_options.yaml`](../analysis_options.yaml)

**Purpose:** analyzer/lint configuration.

**Responsibilities:** enables Flutter lints through `flutter_lints`.

### [`.gitignore`](../.gitignore)

**Purpose:** repository ignore rules.

**Responsibilities:** excludes generated and local files from version control.

### [`devtools_options.yaml`](../devtools_options.yaml)

**Purpose:** Flutter DevTools settings.

## `lib/`

### [`lib/main.dart`](../lib/main.dart)

**Purpose:** app entry point.

**Responsibilities:** imports `RoboRouteApp` and calls `runApp`.

**Important function:** `main`.

## `lib/app/`

### [`app_theme.dart`](../lib/app/app_theme.dart)

**Purpose:** app-wide Material theme.

**Responsibilities:** defines dark color scheme, typography colors, divider style, tooltip style, button styles, list tile style, and switch colors.

**Important function:** `buildRoboRouteTheme`.

### [`robo_route_app.dart`](../lib/app/robo_route_app.dart)

**Purpose:** Flutter app shell.

**Responsibilities:** creates the controller, builds `MaterialApp`, renders the collapsible sidebar, switches between app sections, and displays branding/status UI.

**Important classes/enums:** `RoboRouteApp`, private sidebar widgets, `SidebarToggleButton`.

**Consumes:** `RoboRouteController.section`, saved run and simulation counts for sidebar counters.

**Produces:** navigation commands through `controller.setSection`.

### [`robo_route_controller.dart`](../lib/app/robo_route_controller.dart)

**Purpose:** central application state owner.

**Responsibilities:** owns current scenario, simulation state, selected app section, saved runs, selected comparison run IDs, notice text, timer lifecycle, scenario import/export, run saving/export, and overlay toggles.

**Important classes/enums:** `AppSection`, `RoboRouteController`.

**Consumes:** `ScenarioGenerator`, `SimulationEngine`, `LocalPersistenceService`.

**Produces:** `SimulationState` updates, saved run lists, navigation changes, and persistence calls.

**Notes:** this is the current state-management hub. The project does not currently define Riverpod providers.

## `lib/features/analytics/`

### [`metrics_presenter.dart`](../lib/features/analytics/metrics_presenter.dart)

**Purpose:** formatting helper for metrics.

**Responsibilities:** converts throughput, average delivery, energy per delivery, and utilisation into UI labels.

**Important class:** `MetricsPresenter`.

**Notes:** Dashboard currently calculates many display values inline, so this helper is not the only metrics presentation path.

## `lib/features/cargo/`

### [`cargo_workflows.dart`](../lib/features/cargo/cargo_workflows.dart)

**Purpose:** cargo workflow helper.

**Responsibilities:** returns workflow stage lists and cargo priority weights.

**Important class:** `CargoWorkflowRules`.

**Notes:** `CargoItem.stages` in `scenario_models.dart` duplicates the workflow-stage mapping currently used by the engine.

## `lib/features/comparison/`

### [`comparison_screen.dart`](../lib/features/comparison/comparison_screen.dart)

**Purpose:** saved run comparison screen.

**Responsibilities:** loads selected comparison runs from `RoboRouteController`, excludes empty runs, shows selected run chips, winner cards, metric bars, configuration differences, and a detailed comparison table.

**Important classes:** `ComparisonScreen`, `_WinnerSpec`, `_ComparisonMetric`, `_ConfigRow`.

**Consumes:** `controller.savedRuns`, `controller.comparisonRunIds`, run display helpers.

**Produces:** CSV export calls and navigation back to Run History.

## `lib/features/dashboard/`

### [`dashboard_screen.dart`](../lib/features/dashboard/dashboard_screen.dart)

**Purpose:** operations dashboard UI.

**Responsibilities:** controls simulation start/pause/step/reset, map focus mode, map zoom/fit/center controls, overlay toggles, summary metrics, event log, run summary, and robot inspector.

**Important classes/enums:** `DashboardScreen`, `_LiveToolbar`, `_CompletedToolbar`, `_WarehouseFloorPanel`, `_RobotInspectorDrawer`, `_EventLogPanel`, `_RunSummaryPanel`, `_CompletedAction`.

**Consumes:** `SimulationState` and controller methods.

**Produces:** controller commands such as `start`, `pause`, `step`, `reset`, `selectRobot`, overlay toggles, `saveCurrentRun`, and navigation to comparison/scenario builder.

**Notes:** local UI-only state such as inspector visibility and map transform stays in this widget.

## `lib/features/pathfinding/`

### [`pathfinder.dart`](../lib/features/pathfinding/pathfinder.dart)

**Purpose:** static grid route planner.

**Responsibilities:** implements A* pathfinding over `WarehouseLayout`, supports optional diagonal movement, prevents corner cutting, and accepts extra blocked robot cells.

**Important classes:** `Pathfinder`, `PathResult`.

**Consumes:** `WarehouseLayout`, `GridPoint`.

**Produces:** `PathResult(path, cost)`.

**Used by:** `ScenarioGenerator` connectivity checks and `SimulationEngine` task/charger routing.

## `lib/features/persistence/`

### [`local_persistence_service.dart`](../lib/features/persistence/local_persistence_service.dart)

**Purpose:** local persistence and export.

**Responsibilities:** creates `.roboroute_data/`, opens SQLite, loads/saves saved runs, writes scenario JSON exports, writes saved run JSON summaries, and writes comparison CSV.

**Important class:** `LocalPersistenceService`.

**Consumes:** `SavedRun`, `WarehouseScenario`.

**Produces:** files under `.roboroute_data/runs` and `.roboroute_data/exports`.

**Notes:** only the latest 24 saved runs are loaded.

## `lib/features/renderer/`

### [`warehouse_map.dart`](../lib/features/renderer/warehouse_map.dart)

**Purpose:** simulation map renderer.

**Responsibilities:** loads texture assets, manages an `InteractiveViewer`, maps clicks to robot selection, and paints floor, zones, shelves, stored cargo markers, obstacles, routes, reservations, stations, parking bases, robots, batteries, and grid lines.

**Important classes:** `WarehouseMap`, `WarehouseTextureSet`, `WarehousePainter`.

**Consumes:** `SimulationState`.

**Produces:** drawing only; it does not modify simulation behavior.

## `lib/features/robots/`

### [`robot_selectors.dart`](../lib/features/robots/robot_selectors.dart)

**Purpose:** robot query helper.

**Responsibilities:** filters available robots, low-battery robots, and robot lookup by ID.

**Important class:** `RobotSelectors`.

## `lib/features/run_history/`

### [`run_display_helpers.dart`](../lib/features/run_history/run_display_helpers.dart)

**Purpose:** saved run display and comparison helper.

**Responsibilities:** derives `Completed` or `Empty` status, cleans display names, formats dates/durations/percentages, and returns optional metrics.

**Important enum/functions:** `SavedRunStatus`, `savedRunStatus`, `isComparableRun`, `cleanedRunName`, `averageDeliveryMetric`, `energyPerDeliveryMetric`.

### [`run_history_screen.dart`](../lib/features/run_history/run_history_screen.dart)

**Purpose:** saved run history screen.

**Responsibilities:** displays saved runs with search, filters, sorting, status chips, checkboxes, summary strip, selected-run details, selected-run comparison handoff, delete, save current run, and CSV export.

**Important classes/enums:** `RunHistoryScreen`, `_RunStatusFilter`, `_RunSortMode`.

**Consumes:** `controller.savedRuns`.

**Produces:** `controller.compareRuns`, `controller.deleteSavedRuns`, `controller.saveCurrentRun`, `controller.exportComparisonCsv`.

## `lib/features/scenarios/`

### [`manual_scenario_templates.dart`](../lib/features/scenarios/manual_scenario_templates.dart)

**Purpose:** manual Scenario Builder templates.

**Responsibilities:** creates blank and basic example warehouse layouts.

**Important enum/functions:** `ManualTemplate`, `createManualTemplateLayout`, `createBlankWarehouseLayout`, `createBasicExampleWarehouseLayout`.

### [`scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)

**Purpose:** manual warehouse scenario workspace.

**Responsibilities:** owns draft config/layout, undo/redo, selection, deletion, duplication, resizing, validation, import dialog, export, new warehouse dialog, and Run Scenario flow.

**Important classes/functions:** `ScenarioBuilderScreen`, `_ScenarioValidation`, `_ValidationIssue`, `_validateScenario`, `_isReachable`.

**Consumes:** `RoboRouteController`, `WarehouseMapEditor`, `ScenarioConfig`, `WarehouseLayout`.

**Produces:** draft scenario exports and `controller.runManualScenario` calls.

### [`scenario_generator.dart`](../lib/features/scenarios/scenario_generator.dart)

**Purpose:** seeded scenario generator and manual scenario preparer.

**Responsibilities:** normalizes preset sizes, places stations and parking, creates shelves/obstacles/storage slots, creates robots, checks connectivity, and builds edited scenarios.

**Important class:** `ScenarioGenerator`.

**Consumes:** `ScenarioConfig`, `SeededRandom`, `Pathfinder`.

**Produces:** `WarehouseScenario`.

### [`scenario_models.dart`](../lib/features/scenarios/scenario_models.dart)

**Purpose:** central domain model file.

**Responsibilities:** defines enums, grid points, energy config, scenario config, layout/station/shelf slot models, robot, cargo, task, station runtime, events, metrics, simulation state, scenario serialization, and saved run serialization.

**Important classes/enums:** `GridPoint`, `EnergyConfig`, `ScenarioConfig`, `WarehouseLayout`, `Robot`, `CargoItem`, `TransportTask`, `SimulationMetrics`, `WarehouseScenario`, `SimulationState`, `SavedRun`.

**Used by:** almost every feature.

### [`seeded_random.dart`](../lib/features/scenarios/seeded_random.dart)

**Purpose:** deterministic pseudo-random generator.

**Responsibilities:** linear congruential generator with `nextInt`, `nextDouble`, `chance`, and `pick`.

**Important class:** `SeededRandom`.

### [`warehouse_map_editor.dart`](../lib/features/scenarios/warehouse_map_editor.dart)

**Purpose:** interactive map editing widget.

**Responsibilities:** tool selection, cell painting, erase/select behavior, station renumbering, shelf storage slot preview generation, viewport zoom/fit controls, grid drawing, selection drawing, and lightweight draft validation.

**Important classes/enums/functions:** `WarehouseMapEditor`, `_MapEditorTool`, `_EditorCanvas`, `_EditorPainter`, `withPreviewShelfStorageSlots`.

**Consumes:** `WarehouseLayout`.

**Produces:** updated `WarehouseLayout` through `onChanged`.

## `lib/features/settings/`

### [`settings_screen.dart`](../lib/features/settings/settings_screen.dart)

**Purpose:** small settings/status screen.

**Responsibilities:** shows desktop target, local storage, texture plan, and latest controller notice.

**Important class:** `SettingsScreen`.

## `lib/features/simulation/`

### [`simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart)

**Purpose:** deterministic simulation engine.

**Responsibilities:** creates initial simulation state; advances ticks; creates dynamic cargo; processes station queues; dispatches tasks; ensures routes; performs traffic reservation planning; moves robots; handles pickup/drop-off/charging; updates metrics and events.

**Important classes:** `SimulationEngine`, private `_TrafficReservationPlanner`, `_TrafficReservationPlan`, `_TaskScore`, `_TaskPlan`, `_ChargerPlan`.

**Consumes:** `WarehouseScenario`, `SimulationState`, `Pathfinder`.

**Produces:** new `SimulationState` on each tick.

**Notes:** this file contains most domain orchestration and is a future candidate for decomposition.

## `lib/features/stations/`

### [`station_selectors.dart`](../lib/features/stations/station_selectors.dart)

**Purpose:** station query helper.

**Responsibilities:** selects stations by type and nearest station by Manhattan distance.

**Important class:** `StationSelectors`.

## `lib/shared/widgets/`

### [`app_panel.dart`](../lib/shared/widgets/app_panel.dart)

**Purpose:** shared panel container.

**Responsibilities:** consistent panel surface, border, title row, trailing widget support, and optional expanded child.

**Important class:** `AppPanel`.

### [`metric_tile.dart`](../lib/shared/widgets/metric_tile.dart)

**Purpose:** reusable KPI tile.

**Responsibilities:** displays an icon, value, and label in a bordered metric block.

**Important class:** `MetricTile`.

## Assets

### [`assets/branding/`](../assets/branding/)

Contains the transparent RoboRoute logo mark used by the sidebar.

### [`assets/texture_atlases/`](../assets/texture_atlases/)

Contains texture planning notes and final source tile PNGs loaded by `WarehouseTextureSet`.

## Tests

### [`test/features/scenarios/scenario_generator_test.dart`](../test/features/scenarios/scenario_generator_test.dart)

**Purpose:** current unit test suite for generation, pathfinding, traffic, charging, and selected simulation behavior.

**Covers:** deterministic generation, edge station placement, shelf storage task creation, diagonal corner cutting prevention, deterministic tick advancement, reservations, direct swap prevention, passive yielding, line jams, base return, charger top-up, cargo refill, battery emergency stop, and exact-battery charging.
