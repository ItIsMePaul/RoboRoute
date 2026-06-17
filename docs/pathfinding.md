# Pathfinding

Implemented in:

- [`../lib/features/pathfinding/pathfinder.dart`](../lib/features/pathfinding/pathfinder.dart)
- internal traffic planner in [`../lib/features/simulation/simulation_engine.dart`](../lib/features/simulation/simulation_engine.dart)

## Static Route Pathfinder

`Pathfinder.findPath` implements A* over `WarehouseLayout` grid cells.

Inputs:

- `WarehouseLayout layout`;
- `GridPoint start`;
- `GridPoint goal`;
- `bool allowDiagonal`;
- optional `Set<GridPoint> extraBlocked`.

Output:

- `PathResult.path`: list of grid cells after the start cell;
- `PathResult.cost`;
- `PathResult.found`.

## Traversability

A cell is enterable when:

- it is inside the layout;
- it is not blocked by `layout.isBlocked`;
- it is not in `extraBlocked`.

`layout.isBlocked` currently means shelf or temporary obstacle.

## Neighbours

Cardinal neighbours are always considered:

- up;
- right;
- down;
- left.

Each cardinal move costs `1`.

Diagonal neighbours are considered only when `allowDiagonal` is true. A diagonal move costs `sqrt2`.

## No Corner Cutting

For a diagonal move from `point` to `next`, the pathfinder checks both side cells:

```text
sideA = (point.x + dx, point.y)
sideB = (point.x, point.y + dy)
```

The diagonal is rejected if either side cell is blocked or outside the layout.

## Heuristic

The pathfinder uses `GridPoint.octileDistance(goal)`:

```text
h(n) = diagonal * 1.4 + straight
```

Where:

- `diagonal = min(abs(dx), abs(dy))`;
- `straight = max(abs(dx), abs(dy)) - diagonal`.

The A* score is:

```text
f(n) = g(n) + h(n)
```

## Open and Closed Sets

The open set is a `List<_Node>` sorted by `f` on each iteration. The closed set is a `Set<GridPoint>`.

This is simple and readable, but not as efficient as a binary heap for very large maps.

## Failure Conditions

The pathfinder returns `PathResult(path: [], cost: double.infinity)` when:

- start or goal is outside the layout;
- the goal is blocked;
- the goal is in `extraBlocked`;
- the open set is exhausted.

If `start == goal`, it returns an empty path with cost `0`.

## Traffic Reservation Planner

The simulation engine contains an internal `_TrafficReservationPlanner`. It is a six-tick space-time planner used for next-cell movement approval, not for long-range route creation.

Search state:

```text
(GridPoint point, int time)
```

Actions:

- wait in place;
- cardinal moves;
- diagonal moves if enabled.

It uses:

- vertex reservations: one robot per cell per future tick;
- edge reservations: prevent direct swaps;
- static cell checks against shelves and obstacles;
- dynamic checks against unplanned active robot positions;
- no-corner-cut diagonal rules;
- wait cost `0.75`;
- route deviation penalty `2.0`;
- horizon `6`.

## Traffic Priority

Active robots are ordered front-to-back and then by priority:

1. carrying cargo;
2. assigned charger;
3. urgent task;
4. longer waiting time;
5. assigned task;
6. robot ID.

Passive robots can reserve their current cell. If a passive, unloaded robot blocks a pressure cell, it may be assigned an escape destination.

## Replanning and Partial Paths

When the traffic planner cannot reach the destination inside the six-tick horizon, it can commit a best-progress partial path. If a robot has waited at least two ticks, a safe detour may be used.

If no safe progress exists, the robot reserves a wait action.

## Pathfinding Diagram

```mermaid
flowchart TD
    Request["findPath request"]
    Validate["Validate start, goal, and blocked goal"]
    Start["Insert start node into open list"]
    Select["Sort open list and select lowest f"]
    Goal{"Goal reached?"}
    Reconstruct["Reconstruct path from cameFrom"]
    Neighbours["Generate neighbours"]
    Enter{"Can enter cell?"}
    Corner{"Diagonal corner cut?"}
    Score["Calculate tentative g and f"]
    Better{"Better than existing?"}
    Update["Update cameFrom and gScore"]
    Empty{"Open list empty?"}
    Failure["Return not found"]
    Result["Return PathResult"]

    Request --> Validate
    Validate --> Start
    Start --> Select
    Select --> Goal
    Goal -->|"Yes"| Reconstruct
    Reconstruct --> Result
    Goal -->|"No"| Neighbours
    Neighbours --> Enter
    Enter -->|"No"| Empty
    Enter -->|"Yes"| Corner
    Corner -->|"Blocked"| Empty
    Corner -->|"Clear"| Score
    Score --> Better
    Better -->|"Yes"| Update
    Better -->|"No"| Empty
    Update --> Empty
    Empty -->|"No"| Select
    Empty -->|"Yes"| Failure
```

## Diagnostics

Pathfinder itself does not emit diagnostics. Engine-level route failures may produce task unavailable reasons, route blocked events, route replanning events, and metrics.

## Performance Notes

- Static A* sorts a list each iteration.
- Traffic planning also sorts a list each step.
- This is acceptable for current prototype map sizes but should be profiled before very large maps or high robot counts.
