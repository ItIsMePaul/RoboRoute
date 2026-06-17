# Pathfinding Flow Diagram

```mermaid
flowchart TD
    Request["Pathfinder.findPath"]
    Same{"Start equals goal?"}
    Bounds{"Start and goal inside?"}
    GoalBlocked{"Goal blocked?"}
    Open["Open list with start"]
    Select["Select lowest f node"]
    IsGoal{"Current is goal?"}
    Reconstruct["Reconstruct path"]
    Neighbors["Generate cardinal/diagonal neighbours"]
    Enter{"Can enter?"}
    Corner{"Diagonal corner clear?"}
    Tentative["Calculate tentative g"]
    Better{"New or cheaper?"}
    Add["Update cameFrom/gScore and add node"]
    Empty{"Open empty?"}
    Found["Return found PathResult"]
    Failed["Return empty path with infinity cost"]

    Request --> Same
    Same -->|"Yes"| Found
    Same -->|"No"| Bounds
    Bounds -->|"No"| Failed
    Bounds -->|"Yes"| GoalBlocked
    GoalBlocked -->|"Yes"| Failed
    GoalBlocked -->|"No"| Open
    Open --> Select
    Select --> IsGoal
    IsGoal -->|"Yes"| Reconstruct
    Reconstruct --> Found
    IsGoal -->|"No"| Neighbors
    Neighbors --> Enter
    Enter -->|"No"| Empty
    Enter -->|"Yes"| Corner
    Corner -->|"Blocked"| Empty
    Corner -->|"Clear"| Tentative
    Tentative --> Better
    Better -->|"Yes"| Add
    Better -->|"No"| Empty
    Add --> Empty
    Empty -->|"No"| Select
    Empty -->|"Yes"| Failed
```

## Explanation

The pathfinder is static A*. It considers blocked layout cells and optional extra blocked robot cells. It does not consider future reservations; the engine's traffic planner handles that.

## Referenced Implementation Files

- [`../../lib/features/pathfinding/pathfinder.dart`](../../lib/features/pathfinding/pathfinder.dart)
- [`../../lib/features/scenarios/scenario_models.dart`](../../lib/features/scenarios/scenario_models.dart)

## Key Assumptions

- `layout.isBlocked` means shelves or temporary obstacles.
- Diagonal movement uses side-cell checks to prevent corner cutting.

## Important Edge Cases

- `start == goal` returns an empty path with zero cost.
- A blocked goal fails immediately.
- The path result omits the start cell.
