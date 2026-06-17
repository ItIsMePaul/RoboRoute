# Charging Flow Diagram

```mermaid
flowchart TD
    Robot["Robot considered by dispatch/movement"]
    Low{"Battery below low threshold?"}
    Free{"Free and below top-up threshold?"}
    Task{"Waiting task feasible with charger reserve?"}
    Route["Find charger dock route"]
    Reserved{"Charger reserved by another robot?"}
    Energy{"Enough energy to reach dock?"}
    Move["Move toward charger"]
    Dock{"Route empty at charger dock?"}
    Charge["Charging state"]
    Full{"Battery at capacity?"}
    Idle["Idle"]
    Wait["WaitingForCharger"]
    Stop["EmergencyStop"]

    Robot --> Low
    Low -->|"Yes"| Route
    Low -->|"No"| Free
    Free -->|"Yes"| Route
    Free -->|"No"| Task
    Task -->|"No reserve"| Route
    Task -->|"Feasible"| Idle
    Route --> Reserved
    Reserved -->|"Yes"| Wait
    Reserved -->|"No"| Energy
    Energy -->|"No reachable charger"| Stop
    Energy -->|"Enough"| Move
    Move --> Dock
    Dock -->|"Yes"| Charge
    Dock -->|"No"| Move
    Charge --> Full
    Full -->|"No"| Charge
    Full -->|"Yes"| Idle
```

## Explanation

Charging is not a separate service. It is handled by `SimulationEngine` during task dispatch and movement. Charger docks are adjacent open cells near `StationType.charging` stations.

## Referenced Implementation Files

- [`../../lib/features/simulation/simulation_engine.dart`](../../lib/features/simulation/simulation_engine.dart)
- [`../../lib/features/scenarios/scenario_models.dart`](../../lib/features/scenarios/scenario_models.dart)

## Key Assumptions

- Charger station cells are visual station cells; robots route to an adjacent dock cell.
- Charger reservation is represented through `Robot.assignedChargerId`.

## Important Edge Cases

- A robot that arrives at a charger dock with exactly zero battery can enter `charging`.
- Task assignment requires energy for route, action costs, safety reserve, and reaching a charger after drop-off.
- If a robot cannot reach a charger after work, it enters emergency stop.
