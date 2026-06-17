# Known Limitations

These limitations are based on the current repository, not future plans.

## Architecture

- `simulation_engine.dart` contains many responsibilities in one file: cargo creation, station processing, dispatching, routing, traffic reservations, movement, charging, metrics, and events.
- `scenario_builder_screen.dart` and `dashboard_screen.dart` are large UI files with many private widgets and helpers.
- Riverpod, GoRouter, Drift, FL Chart, and JSON annotation dependencies are present but not central to the current implementation.

## State Management

- The app uses one `ChangeNotifier` controller rather than a provider graph.
- Scenario Builder draft state is local widget state and is not reusable outside the screen.

## Persistence and Schema

- Saved runs store only summary metadata and metrics, not the full scenario, robot history, event log, task history, or time series.
- Saved runs do not store explicit status, scenario version, map size, or layout snapshot.
- Scenario import has no full schema migration layer.
- Saved runs are limited to the latest 24 loaded rows.

## Testing

- Tests are concentrated in one file.
- There are no current widget tests for the Dashboard, Scenario Builder, Run History, or Comparison screens.
- Persistence and import/export error paths are not covered.
- Performance tests are not present.

## Pathfinding and Traffic

- Static A* uses a sorted list as the open set, not a priority queue.
- The traffic reservation planner has a fixed six-tick horizon.
- Traffic reservations exposed to the UI are next-tick only.
- Conflict and waiting behavior is deterministic but still a prototype approximation of warehouse traffic control.

## UI

- Some settings are informational rather than configurable controls.
- Run comparison charts are custom bars, not full time-series charts.

## Assets

- The renderer uses current source tile PNGs and drawn fallbacks.
- No texture atlas packing is implemented despite the texture atlas planning note.

## Platform Scope

- Platform folders exist for Windows, macOS, and Linux, but platform-specific packaging, installers, and release automation are not documented or implemented here.
