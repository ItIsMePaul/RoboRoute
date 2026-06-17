# Robot and Task Lifecycle Diagram

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> MovingToPickup: task assigned
    ReturningToBase --> MovingToPickup: task assigned
    WaitingForPath --> MovingToPickup: route/task resumes

    MovingToPickup --> Loading: pickup reached
    Loading --> MovingToDestination: cargo picked up
    MovingToDestination --> Unloading: drop-off reached
    Unloading --> Idle: task complete

    Idle --> ReturningToBase: no task and base available
    ReturningToBase --> Idle: base reached

    Idle --> MovingToCharger: low battery or top-up
    WaitingForCharger --> MovingToCharger: charger route found
    MovingToCharger --> Charging: charger dock reached
    Charging --> Idle: battery full

    MovingToPickup --> WaitingForPath: reserved traffic wait
    MovingToDestination --> WaitingForPath: reserved traffic wait
    ReturningToBase --> WaitingForPath: reserved traffic wait
    WaitingForPath --> EmergencyStop: battery depleted while waiting
    MovingToPickup --> EmergencyStop: cannot pay movement
    MovingToDestination --> EmergencyStop: cannot pay movement
    Idle --> EmergencyStop: cannot reach charger after work
```

## Explanation

This diagram uses the actual `RobotState` enum names, formatted as title case. The engine often changes state through `Robot.copyWith` while handling dispatch, route planning, movement, arrival interactions, and charging.

## Referenced Implementation Files

- [`../../lib/features/scenarios/scenario_models.dart`](../../lib/features/scenarios/scenario_models.dart)
- [`../../lib/features/simulation/simulation_engine.dart`](../../lib/features/simulation/simulation_engine.dart)

## Key Assumptions

- `loading` and `unloading` exist in the enum, but current transitions happen quickly inside arrival handling.
- Task state and robot state are related but stored separately.

## Important Edge Cases

- A robot can be available while returning to base or waiting for path if it has no task/cargo/charger assignment.
- Emergency stop clears route and prevents further movement.
- Charger routing may happen before task assignment when reserve is too low.
