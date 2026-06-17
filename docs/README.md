# RoboRoute Documentation

This documentation describes the current RoboRoute implementation as it exists in the repository. It intentionally avoids describing features that are only planned.

## Start Here

- [Getting started](getting-started.md)
- [Project structure](project-structure.md)
- [Architecture](architecture.md)
- [Codebase reference](codebase-reference.md)

## Core Systems

- [Data models](data-models.md)
- [Scenario Builder](scenario-builder.md)
- [Simulation engine](simulation-engine.md)
- [Pathfinding](pathfinding.md)
- [Operations Dashboard](operations-dashboard.md)
- [State management](state-management.md)
- [Import/export](import-export.md)

## Development

- [Testing](testing.md)
- [Extending the project](extending-the-project.md)
- [Known limitations](known-limitations.md)

## Diagrams

- [System overview](diagrams/system-overview.md)
- [Scenario flow](diagrams/scenario-flow.md)
- [Simulation loop](diagrams/simulation-loop.md)
- [Pathfinding flow](diagrams/pathfinding-flow.md)
- [Reservation flow](diagrams/reservation-flow.md)
- [State data flow](diagrams/state-data-flow.md)
- [Robot/task lifecycle](diagrams/robot-task-lifecycle.md)
- [Charging flow](diagrams/charging-flow.md)

## Source Areas

The most important implementation files are:

- [`../lib/app/robo_route_controller.dart`](../lib/app/robo_route_controller.dart)
- [`../lib/features/scenarios/scenario_models.dart`](../lib/features/scenarios/scenario_models.dart)
- [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)
- [`../lib/features/scenarios/warehouse_map_editor.dart`](../lib/features/scenarios/warehouse_map_editor.dart)
- [`../lib/features/scenarios/scenario_generator.dart`](../lib/features/scenarios/scenario_generator.dart)
- [`../lib/features/simulation/simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart)
- [`../lib/features/pathfinding/pathfinder.dart`](../lib/features/pathfinding/pathfinder.dart)
- [`../lib/features/renderer/warehouse_map.dart`](../lib/features/renderer/warehouse_map.dart)
- [`../lib/features/dashboard/dashboard_screen.dart`](../lib/features/dashboard/dashboard_screen.dart)
- [`../lib/features/persistence/local_persistence_service.dart`](../lib/features/persistence/local_persistence_service.dart)
