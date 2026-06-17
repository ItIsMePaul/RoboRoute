import 'scenario_models.dart';

enum ManualTemplate { blank, basicExample }

extension ManualTemplateLabel on ManualTemplate {
  String get label {
    return switch (this) {
      ManualTemplate.blank => 'Blank',
      ManualTemplate.basicExample => 'Basic Example',
    };
  }
}

WarehouseLayout createManualTemplateLayout({
  required ManualTemplate template,
  required int width,
  required int height,
}) {
  return switch (template) {
    ManualTemplate.blank => createBlankWarehouseLayout(width, height),
    ManualTemplate.basicExample => createBasicExampleWarehouseLayout(
        width,
        height,
      ),
  };
}

WarehouseLayout createBlankWarehouseLayout(int width, int height) {
  return WarehouseLayout(
    width: width,
    height: height,
    shelves: const {},
    temporaryObstacles: const {},
    stations: const [],
    parkingPoints: const [],
  );
}

WarehouseLayout createBasicExampleWarehouseLayout(int width, int height) {
  final safeWidth = width.clamp(12, 80).toInt();
  final safeHeight = height.clamp(10, 60).toInt();
  final stations = <WarehouseStation>[
    WarehouseStation(
      id: 'inbound-1',
      type: StationType.inbound,
      position: GridPoint(1, safeHeight ~/ 2),
      capacity: 4,
      processingTicks: 3,
    ),
    WarehouseStation(
      id: 'packing-1',
      type: StationType.packing,
      position: GridPoint((safeWidth * 0.68).floor(), safeHeight ~/ 2),
      capacity: 3,
      processingTicks: 6,
    ),
    WarehouseStation(
      id: 'outbound-1',
      type: StationType.outbound,
      position: GridPoint(safeWidth - 2, safeHeight ~/ 2),
      capacity: 5,
      processingTicks: 2,
    ),
    WarehouseStation(
      id: 'charger-1',
      type: StationType.charging,
      position: GridPoint(2, safeHeight - 2),
      capacity: 1,
      processingTicks: 0,
    ),
    WarehouseStation(
      id: 'charger-2',
      type: StationType.charging,
      position: GridPoint(safeWidth - 3, 1),
      capacity: 1,
      processingTicks: 0,
    ),
  ];

  final reserved = <GridPoint>{
    for (final station in stations) station.position,
  };
  final shelves = <GridPoint>{};
  final shelfColumns = [
    for (var x = 5; x < safeWidth - 5; x += 4) x,
  ];
  for (final x in shelfColumns) {
    for (var y = 2; y < safeHeight - 2; y++) {
      if (y % 5 == 0 || y == safeHeight ~/ 2) {
        continue;
      }
      final point = GridPoint(x, y);
      if (!reserved.contains(point)) {
        shelves.add(point);
      }
    }
  }

  final parkingPoints = [
    for (var i = 0; i < 6; i++)
      GridPoint((3 + i).clamp(1, safeWidth - 2).toInt(), safeHeight - 2),
  ].where((point) => !reserved.contains(point)).toList();

  return WarehouseLayout(
    width: safeWidth,
    height: safeHeight,
    shelves: shelves,
    temporaryObstacles: const {},
    stations: stations,
    parkingPoints: parkingPoints,
  );
}
