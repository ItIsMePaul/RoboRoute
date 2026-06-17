# Testing

## Commands

```bash
flutter analyze
flutter test
```

## Current Test Structure

```text
test/
  features/
    scenarios/
      scenario_generator_test.dart
```

## Current Coverage

[`../test/features/scenarios/scenario_generator_test.dart`](../test/features/scenarios/scenario_generator_test.dart) covers more than scenario generation. It includes tests for:

- deterministic layout generation from the same seed/config;
- edge placement for inbound/outbound and charger spread;
- shelf storage before packing;
- no diagonal corner cutting in pathfinding;
- deterministic tick advancement;
- robot replanning around another robot;
- reservation same-cell conflict behavior;
- direct swap prevention;
- traffic cooldown behavior;
- passive robot yielding;
- waiting robot detours;
- line jam front-to-back movement;
- idle robot returning to base;
- free robot top-up at charger dock;
- task generator workload refill;
- battery emergency stop when next movement cannot be paid;
- routing to charger after delivery when reserve is low;
- exact-battery charger arrival.

## Missing or Thin Areas

The current repository does not yet have dedicated tests for:

- Scenario Builder widgets;
- Dashboard widgets;
- Run History and Comparison widgets;
- persistence file/SQLite behavior;
- import/export error cases;
- every `SimulationMetrics` field;
- large-map performance;
- texture-loading fallback behavior.

## Recommended Future Test Split

As the project grows, split tests into:

```text
test/features/pathfinding/
test/features/simulation/
test/features/scenarios/
test/features/persistence/
test/features/dashboard/
```

Keep deterministic seeds in tests whenever randomness is involved.
