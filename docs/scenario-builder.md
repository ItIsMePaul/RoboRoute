# Scenario Builder

Implemented in:

- [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)
- [`../lib/features/scenarios/warehouse_map_editor.dart`](../lib/features/scenarios/warehouse_map_editor.dart)
- [`../lib/features/scenarios/manual_scenario_templates.dart`](../lib/features/scenarios/manual_scenario_templates.dart)
- [`../lib/features/scenarios/scenario_generator.dart`](../lib/features/scenarios/scenario_generator.dart)

## Purpose

The Scenario Builder is a manual warehouse editor. It lets the user create a draft layout, validate it, export it, import JSON, and start a simulation from it.

## Draft State

`ScenarioBuilderScreen` owns local draft state:

- `_draftConfig`;
- `_draftLayout`;
- `_undoStack`;
- `_redoStack`;
- `_modified`;
- `_showGrid`;
- `_showValidation`;
- `_selectedPoint`.

This draft state is not written into `RoboRouteController` until the user runs the scenario or exports/imports through controller methods.

## New Warehouses and Templates

Manual templates are defined in `manual_scenario_templates.dart`:

- `ManualTemplate.blank`;
- `ManualTemplate.basicExample`.

`createBlankWarehouseLayout` creates an empty layout. `createBasicExampleWarehouseLayout` places inbound, packing, outbound, two chargers, shelves, and six parking points within clamped dimensions.

## Map Tools

`WarehouseMapEditor` supports these tools:

- select;
- erase;
- shelf;
- obstacle;
- inbound;
- packing;
- outbound;
- charger;
- robot base.

There is no manual storage-station placement tool. Storage is represented by derived `ShelfStorageSlot` entries.

## Editing Behavior

When a tool paints a cell:

1. Existing shelf, obstacle, station, or parking data at that cell is cleared.
2. The new object is added according to the active tool.
3. Inbound, packing, and outbound are single-station types in the editor, so adding a new one removes the previous station of that type.
4. Stations are renumbered.
5. Shelf storage slots are regenerated for preview.
6. The widget emits the updated `WarehouseLayout`.

## Selection, Delete, Duplicate

Selection details are derived from the current layout. The screen can delete the selected cell. It can duplicate shelves, obstacles, and robot bases to the nearest open cell.

## Undo and Redo

`_EditorSnapshot` stores draft config and layout. The undo stack is capped at 80 snapshots. New edits clear the redo stack.

## Resize

Resizing clamps the map to:

- minimum width/height: `8 x 8`;
- maximum width/height: `80 x 60`.

Objects outside the new bounds are removed.

## Validation

`_validateScenario` checks:

- minimum dimensions;
- one inbound zone;
- one packing zone;
- one outbound zone;
- at least one charger;
- at least one robot base;
- robot count not greater than bases;
- at least one shelf with an open adjacent access cell;
- overlapping objects;
- robot bases with open exits;
- station reachability from the first base;
- charger ratio warning;
- no spare bases warning;
- high blocked-cell density warning;
- unusually high urgent probability warning;
- very short simulation duration warning.

Blocking errors disable **Run Scenario**.

## Import and Export

Export calls `RoboRouteController.exportDraftScenario`, which builds an edited scenario and saves JSON through `LocalPersistenceService`.

Import is a paste dialog. It decodes JSON with `WarehouseScenario.fromJson`, then replaces the draft config and layout with the imported scenario data.

## Run Scenario Flow

```mermaid
flowchart TD
    Start["Open Scenario Builder"]
    Draft["Edit local draft config and layout"]
    Validate["Validate draft"]
    Errors{"Blocking errors?"}
    Warnings{"Warnings?"}
    Confirm["Confirm run with warnings"]
    Build["Controller builds edited scenario"]
    Initial["SimulationEngine.initialState"]
    Dashboard["Open Dashboard and start"]

    Start --> Draft
    Draft --> Validate
    Validate --> Errors
    Errors -->|"Yes"| Draft
    Errors -->|"No"| Warnings
    Warnings -->|"Yes"| Confirm
    Warnings -->|"No"| Build
    Confirm --> Build
    Build --> Initial
    Initial --> Dashboard
```

`ScenarioBuilderScreen._runScenario` calls `RoboRouteController.runManualScenario`, which creates a scenario, switches to the Dashboard, and starts the simulation.

## Known Boundaries

- Storage shelves are derived from shelf access cells; they are not manually placed as storage stations.
- Import validation is limited to JSON parsing and model constructors.
- The editor is UI-owned state, not a reusable provider/notifier.
