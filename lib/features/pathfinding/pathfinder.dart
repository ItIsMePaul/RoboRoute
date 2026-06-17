import 'dart:math';

import '../scenarios/scenario_models.dart';

class PathResult {
  const PathResult({
    required this.path,
    required this.cost,
  });

  final List<GridPoint> path;
  final double cost;

  bool get found => path.isNotEmpty;
}

class Pathfinder {
  const Pathfinder();

  PathResult findPath({
    required WarehouseLayout layout,
    required GridPoint start,
    required GridPoint goal,
    required bool allowDiagonal,
    Set<GridPoint> extraBlocked = const {},
  }) {
    if (start == goal) {
      return const PathResult(path: [], cost: 0);
    }
    if (!layout.isInside(start) || !layout.isInside(goal)) {
      return const PathResult(path: [], cost: double.infinity);
    }
    if (layout.isBlocked(goal) || extraBlocked.contains(goal)) {
      return const PathResult(path: [], cost: double.infinity);
    }

    final open = <_Node>[
      _Node(
        point: start,
        g: 0,
        f: start.octileDistance(goal),
      ),
    ];
    final cameFrom = <GridPoint, GridPoint>{};
    final gScore = <GridPoint, double>{start: 0};
    final closed = <GridPoint>{};

    while (open.isNotEmpty) {
      open.sort((a, b) => a.f.compareTo(b.f));
      final current = open.removeAt(0);
      if (current.point == goal) {
        final path = _reconstructPath(cameFrom, current.point);
        return PathResult(path: path, cost: current.g);
      }
      if (closed.contains(current.point)) {
        continue;
      }
      closed.add(current.point);

      for (final neighbor in _neighbors(
        layout: layout,
        point: current.point,
        allowDiagonal: allowDiagonal,
        extraBlocked: extraBlocked,
      )) {
        if (closed.contains(neighbor.point)) {
          continue;
        }
        final tentative = current.g + neighbor.cost;
        final existing = gScore[neighbor.point];
        if (existing == null || tentative < existing) {
          cameFrom[neighbor.point] = current.point;
          gScore[neighbor.point] = tentative;
          open.add(
            _Node(
              point: neighbor.point,
              g: tentative,
              f: tentative + neighbor.point.octileDistance(goal),
            ),
          );
        }
      }
    }

    return const PathResult(path: [], cost: double.infinity);
  }

  List<GridPoint> _reconstructPath(
    Map<GridPoint, GridPoint> cameFrom,
    GridPoint current,
  ) {
    final path = <GridPoint>[current];
    while (cameFrom.containsKey(current)) {
      current = cameFrom[current]!;
      path.insert(0, current);
    }
    if (path.isNotEmpty) {
      path.removeAt(0);
    }
    return path;
  }

  Iterable<_Neighbor> _neighbors({
    required WarehouseLayout layout,
    required GridPoint point,
    required bool allowDiagonal,
    required Set<GridPoint> extraBlocked,
  }) sync* {
    const cardinal = [
      GridPoint(0, -1),
      GridPoint(1, 0),
      GridPoint(0, 1),
      GridPoint(-1, 0),
    ];
    const diagonal = [
      GridPoint(1, -1),
      GridPoint(1, 1),
      GridPoint(-1, 1),
      GridPoint(-1, -1),
    ];

    for (final offset in cardinal) {
      final next = GridPoint(point.x + offset.x, point.y + offset.y);
      if (_canEnter(layout, next, extraBlocked)) {
        yield _Neighbor(next, 1);
      }
    }

    if (!allowDiagonal) {
      return;
    }

    for (final offset in diagonal) {
      final next = GridPoint(point.x + offset.x, point.y + offset.y);
      final sideA = GridPoint(point.x + offset.x, point.y);
      final sideB = GridPoint(point.x, point.y + offset.y);
      if (!_canEnter(layout, next, extraBlocked)) {
        continue;
      }
      if (!_canEnter(layout, sideA, extraBlocked)) {
        continue;
      }
      if (!_canEnter(layout, sideB, extraBlocked)) {
        continue;
      }
      yield _Neighbor(next, sqrt2);
    }
  }

  bool _canEnter(
    WarehouseLayout layout,
    GridPoint point,
    Set<GridPoint> extraBlocked,
  ) {
    return layout.isInside(point) &&
        !layout.isBlocked(point) &&
        !extraBlocked.contains(point);
  }
}

class _Node {
  const _Node({
    required this.point,
    required this.g,
    required this.f,
  });

  final GridPoint point;
  final double g;
  final double f;
}

class _Neighbor {
  const _Neighbor(this.point, this.cost);

  final GridPoint point;
  final double cost;
}

