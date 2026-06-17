import '../scenarios/scenario_models.dart';

class StationSelectors {
  const StationSelectors();

  List<WarehouseStation> byType(
    WarehouseLayout layout,
    StationType type,
  ) {
    return layout.stations.where((station) => station.type == type).toList();
  }

  WarehouseStation? nearest(
    WarehouseLayout layout,
    GridPoint from,
    StationType type,
  ) {
    final matches = byType(layout, type);
    if (matches.isEmpty) {
      return null;
    }
    matches.sort(
      (a, b) => a.position
          .manhattanDistance(from)
          .compareTo(b.position.manhattanDistance(from)),
    );
    return matches.first;
  }
}

