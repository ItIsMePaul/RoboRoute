# Operations Dashboard

Implemented in:

- [`../lib/features/dashboard/dashboard_screen.dart`](../lib/features/dashboard/dashboard_screen.dart)
- [`../lib/features/renderer/warehouse_map.dart`](../lib/features/renderer/warehouse_map.dart)
- [`../lib/app/robo_route_controller.dart`](../lib/app/robo_route_controller.dart)

## Purpose

The Operations Dashboard is the primary simulation workspace. It shows the live warehouse map, controls simulation state, displays summary metrics, and exposes the robot inspector, event log, and run summary.

## Lifecycle States

Dashboard status is derived from `SimulationState`:

- ready: tick 0 and not running;
- running: `isRunning == true`;
- paused: tick > 0 and not completed;
- completed: tick >= `simulationDuration`.

## Toolbar

Live toolbar actions:

- Start / Pause;
- Step when paused;
- Reset;
- Inspector toggle.

Completed toolbar actions:

- Run Again;
- Save Run when metrics exist;
- Inspector;
- menu actions for Compare Runs, Reset, and Return to Scenario Builder.

## Map

`WarehouseMap` consumes `SimulationState` and renders through `WarehousePainter`.

Map features:

- interactive pan and zoom;
- robot click selection;
- texture-backed floor, shelves, obstacles, stations, and robots;
- drawn fallback shapes if textures fail to load;
- route overlay;
- reservation overlay;
- battery bars;
- station queue badges;
- selected robot highlight.

## Map Controls

`DashboardScreen` owns a `TransformationController` and supports:

- zoom in;
- zoom out;
- fit map;
- center selected robot;
- focus map mode.

Focus mode hides the inspector and lower panels while preserving previous inspector state.

## Overlays

Overlay booleans live on `SimulationState`:

- `showRoutes`;
- `showReservations`;
- `showBattery`;
- `showStationQueues`.

Dashboard toggles call controller methods that copy the simulation state.

## Summary Metrics

The dashboard uses `SimulationMetrics` and scenario data to display:

- robot active count;
- tasks and waiting tasks;
- chargers;
- layout complexity;
- throughput;
- average delivery;
- energy per delivery;
- utilisation;
- conflicts.

Some values are unavailable until cargo or task metrics exist.

## Event Log

The event log displays `SimulationEvent` entries from `SimulationState.events`. The engine caps events to the latest 160.

The dashboard includes a compact panel and a larger event log dialog.

## Run Summary

The run summary displays progress bars for:

- throughput;
- task completion;
- energy usage;
- robot utilisation.

When metrics are unavailable, it shows an empty state.

## Robot Inspector

The inspector opens when a robot is selected or manually pinned. It includes tabs/sections for:

- overview;
- route;
- diagnostics.

It reads selected robot data from `SimulationState.selectedRobot`.

## Save Run and Compare

Saving calls `RoboRouteController.saveCurrentRun`, which creates a `SavedRun` and persists it.

Comparison navigation uses `controller.setSection(AppSection.comparison)` or selected runs from Run History.

## Important Boundaries

- The Dashboard does not advance simulation rules directly.
- `WarehousePainter` renders state and does not alter state.
- Dashboard owns UI-only state such as inspector width and map transform.
