# Simulation Loop Diagram

```mermaid
flowchart TD
    Start["SimulationEngine.advance"]
    Duration{"Reached duration?"}
    Tick["Increment tick"]
    Random["Create seeded tick random"]
    Cargo["Create dynamic cargo"]
    Stations["Process station queues"]
    Dispatch["Dispatch tasks / charger routes"]
    Routes["Ensure robot routes"]
    Traffic["Traffic reservation plan"]
    Move["Move, wait, charge, or stop robots"]
    Arrival["Handle pickup/drop-off/charging start"]
    Metrics["Merge metrics and events"]
    Cap["Keep latest 160 events"]
    Return["Return SimulationState"]

    Start --> Duration
    Duration -->|"Yes"| Return
    Duration -->|"No"| Tick
    Tick --> Random
    Random --> Cargo
    Cargo --> Stations
    Stations --> Dispatch
    Dispatch --> Routes
    Routes --> Traffic
    Traffic --> Move
    Move --> Arrival
    Arrival --> Metrics
    Metrics --> Cap
    Cap --> Return
```

## Explanation

The engine copies runtime lists/maps, advances them locally, and returns an updated `SimulationState`. The controller stores that new state.

## Referenced Implementation Files

- [`../../lib/features/simulation/simulation_engine.dart`](../../lib/features/simulation/simulation_engine.dart)
- [`../../lib/features/scenarios/scenario_models.dart`](../../lib/features/scenarios/scenario_models.dart)
- [`../../lib/app/robo_route_controller.dart`](../../lib/app/robo_route_controller.dart)

## Key Assumptions

- Randomness is derived from scenario seed and tick.
- Tick order is deterministic for a given state.

## Important Edge Cases

- Duration reached returns a stopped state.
- Battery failures may move robots to `emergencyStop`.
- Events are truncated to 160 entries.
