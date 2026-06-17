# Scenario Flow Diagram

```mermaid
flowchart TD
    Open["Open Scenarios section"]
    LocalDraft["Create local draft config/layout"]
    NewTemplate["New blank/basic template"]
    Edit["Edit cells and settings"]
    PreviewSlots["Preview shelf storage slots"]
    Validate["Validate scenario"]
    Errors{"Errors?"}
    Warnings{"Warnings?"}
    Export["Export draft JSON"]
    Import["Import pasted JSON"]
    Run["Run Scenario"]
    Build["ScenarioGenerator.buildEditedScenario"]
    Init["SimulationEngine.initialState"]
    Dashboard["Dashboard section"]

    Open --> LocalDraft
    LocalDraft --> Edit
    NewTemplate --> Edit
    Import --> LocalDraft
    Edit --> PreviewSlots
    PreviewSlots --> Validate
    Validate --> Errors
    Errors -->|"Yes"| Edit
    Errors -->|"No"| Warnings
    Warnings -->|"Confirm"| Run
    Warnings -->|"No warnings"| Run
    Edit --> Export
    Run --> Build
    Build --> Init
    Init --> Dashboard
```

## Explanation

Scenario Builder keeps local draft state until a run or export/import action. `WarehouseMapEditor` emits updated layouts and recalculates shelf storage slot previews. Validation gates the Run Scenario button.

## Referenced Implementation Files

- [`../../lib/features/scenarios/scenario_builder_screen.dart`](../../lib/features/scenarios/scenario_builder_screen.dart)
- [`../../lib/features/scenarios/warehouse_map_editor.dart`](../../lib/features/scenarios/warehouse_map_editor.dart)
- [`../../lib/features/scenarios/manual_scenario_templates.dart`](../../lib/features/scenarios/manual_scenario_templates.dart)
- [`../../lib/app/robo_route_controller.dart`](../../lib/app/robo_route_controller.dart)

## Key Assumptions

- Manual scenarios are built through `ScenarioGenerator.buildEditedScenario`.
- The current builder has local state rather than external providers.

## Important Edge Cases

- Warnings can be accepted by the user.
- Blocking errors prevent running.
- Resizing clips objects outside the new dimensions.
