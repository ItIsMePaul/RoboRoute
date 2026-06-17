# Reservation Flow Diagram

```mermaid
sequenceDiagram
    participant Engine as SimulationEngine._moveRobots
    participant Planner as _TrafficReservationPlanner
    participant Table as Vertex/Edge Reservations
    participant Robot as Robot

    Engine->>Planner: Build destinations and robots
    Planner->>Table: Reserve time 0 robot positions
    Planner->>Planner: Identify active and passive robots
    Planner->>Planner: Order active robots front-to-back and by priority
    loop Each active robot
        Planner->>Table: Search 6-tick path with wait/move actions
        alt Safe movement path
            Planner->>Table: Reserve vertices and edges
            Planner-->>Engine: Approve next cell
        else No safe progress
            Planner->>Table: Reserve hold/wait
            Planner-->>Engine: Mark robot waiting
        end
    end
    Engine->>Robot: Apply move, wait cost, or charging behavior
    Engine-->>Engine: Store next-tick reservations on SimulationState
```

## Explanation

The traffic planner approves only the next movement cell, but it searches over a six-tick horizon. It uses vertex reservations to avoid two robots occupying the same future cell and edge reservations to avoid direct swaps.

## Referenced Implementation Files

- [`../../lib/features/simulation/simulation_engine.dart`](../../lib/features/simulation/simulation_engine.dart)
- [`../../lib/features/scenarios/scenario_models.dart`](../../lib/features/scenarios/scenario_models.dart)

## Key Assumptions

- Reservation horizon is fixed at six ticks.
- Wait actions are valid reservations.
- UI overlay shows only next-tick reservations.

## Important Edge Cases

- Direct swaps are rejected by reverse edge lookup.
- Diagonal moves must pass side-cell checks and side reservation checks.
- Passive unloaded robots can yield to escape pressure cells.
- Waiting robots increment conflict count.
