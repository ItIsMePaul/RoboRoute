# Import and Export

Implemented in:

- [`../lib/features/persistence/local_persistence_service.dart`](../lib/features/persistence/local_persistence_service.dart)
- [`../lib/features/scenarios/scenario_models.dart`](../lib/features/scenarios/scenario_models.dart)
- [`../lib/features/scenarios/scenario_builder_screen.dart`](../lib/features/scenarios/scenario_builder_screen.dart)
- [`../lib/app/robo_route_controller.dart`](../lib/app/robo_route_controller.dart)

## Storage Root

The default local storage root is:

```text
.roboroute_data/
```

Subdirectories:

- `.roboroute_data/runs`;
- `.roboroute_data/exports`.

SQLite database:

```text
.roboroute_data/roboroute.sqlite
```

## Scenario JSON Export

Scenario export writes a pretty JSON file named from the scenario name and timestamp:

```text
.roboroute_data/exports/<safe-name>-<timestamp>.scenario.json
```

Export is performed through `LocalPersistenceService.saveScenarioExport`.

## Scenario JSON Shape

`WarehouseScenario.toJson()` writes:

```json
{
  "schemaVersion": 1,
  "config": {},
  "layout": {},
  "robots": []
}
```

Important nested data:

- `config`: `ScenarioConfig`;
- `layout`: `WarehouseLayout`;
- `robots`: list of `Robot`.

## Scenario Import

The Scenario Builder import dialog accepts pasted JSON. It calls:

```text
WarehouseScenario.fromJson(decoded)
```

The imported scenario updates the draft config and layout. It does not perform a separate schema migration or deep validation step beyond constructors and normal Scenario Builder validation.

## Saved Runs

Saved runs are represented by `SavedRun`.

Fields:

- `id`;
- `scenarioName`;
- `seed`;
- `finishedAt`;
- `durationTicks`;
- `robotCount`;
- `chargerCount`;
- `metrics`.

Saved run summaries are stored in SQLite as JSON payloads in a `runs` table:

```sql
CREATE TABLE IF NOT EXISTS runs (
  id TEXT PRIMARY KEY,
  finished_at TEXT NOT NULL,
  payload TEXT NOT NULL
)
```

The service deletes and rewrites saved runs when saving.

## Saved Run JSON Files

`saveRunSummary` also writes individual JSON summaries under:

```text
.roboroute_data/runs/<run-id>.json
```

## CSV Export

`exportRunsCsv` writes:

```text
.roboroute_data/exports/roboroute-run-comparison.csv
```

CSV columns:

- id;
- scenario;
- seed;
- robots;
- chargers;
- ticks;
- completed cargo;
- throughput;
- average delivery;
- energy per delivery;
- utilisation;
- conflicts.

## Runtime Values Not Saved in `SavedRun`

Saved run summaries do not currently store:

- full scenario layout;
- full task list;
- full cargo list;
- full robot list;
- event log;
- map overlay state;
- selected robot;
- explicit status;
- scenario schema version;
- map size.

## Backwards Compatibility

Some model `fromJson` constructors provide defaults for fields that may be absent. There is no general schema migration system yet.

## Error Handling

Scenario import exceptions are caught by the UI and shown as a snackbar. Local persistence opens and disposes the SQLite database per operation.
