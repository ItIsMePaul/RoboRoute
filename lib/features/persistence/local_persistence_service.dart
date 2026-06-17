import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../scenarios/scenario_models.dart';

class LocalPersistenceService {
  LocalPersistenceService({
    Directory? rootDirectory,
  }) : _rootDirectory = rootDirectory ?? Directory('.roboroute_data');

  final Directory _rootDirectory;

  Directory get _runsDirectory => Directory('${_rootDirectory.path}/runs');

  Directory get _exportsDirectory => Directory('${_rootDirectory.path}/exports');

  File get _databaseFile => File('${_rootDirectory.path}/roboroute.sqlite');

  Future<void> ensureReady() async {
    await _rootDirectory.create(recursive: true);
    await _runsDirectory.create(recursive: true);
    await _exportsDirectory.create(recursive: true);
  }

  Future<List<SavedRun>> loadRuns() async {
    await ensureReady();
    final database = _openDatabase();
    try {
      final rows = database.select(
        'SELECT payload FROM runs ORDER BY finished_at DESC LIMIT 24',
      );
      return rows
          .map(
            (row) => SavedRun.fromJson(
              (jsonDecode(row['payload'] as String) as Map)
                  .cast<String, Object?>(),
            ),
          )
          .toList();
    } finally {
      database.dispose();
    }
  }

  Future<void> saveRuns(List<SavedRun> runs) async {
    await ensureReady();
    final database = _openDatabase();
    try {
      database.execute('DELETE FROM runs');
      final statement = database.prepare(
        'INSERT OR REPLACE INTO runs (id, finished_at, payload) VALUES (?, ?, ?)',
      );
      try {
        for (final run in runs) {
          statement.execute([
            run.id,
            run.finishedAt.toIso8601String(),
            jsonEncode(run.toJson()),
          ]);
        }
      } finally {
        statement.dispose();
      }
    } finally {
      database.dispose();
    }
  }

  Future<String> saveScenarioExport(WarehouseScenario scenario) async {
    await ensureReady();
    final safeName = _safeFileName(scenario.config.name);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final file = File(
      '${_exportsDirectory.path}/$safeName-$stamp.scenario.json',
    );
    await file.writeAsString(scenario.toPrettyJson());
    return file.path;
  }

  Future<String> saveRunSummary(SavedRun run) async {
    await ensureReady();
    final file = File('${_runsDirectory.path}/${run.id}.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(run.toJson()),
    );
    return file.path;
  }

  Future<String> exportRunsCsv(List<SavedRun> runs) async {
    await ensureReady();
    final file = File(
      '${_exportsDirectory.path}/roboroute-run-comparison.csv',
    );
    final buffer = StringBuffer()
      ..writeln(
        'id,scenario,seed,robots,chargers,ticks,completed_cargo,throughput,avg_delivery,energy_per_delivery,utilisation,conflicts',
      );
    for (final run in runs) {
      final metrics = run.metrics;
      final duration = run.durationTicks == 0 ? 1 : run.durationTicks;
      final throughput = metrics.completedCargoItems / duration;
      final utilisation = metrics.utilisationFor(
        run.robotCount,
        duration,
      );
      buffer.writeln(
        [
          run.id,
          _csv(run.scenarioName),
          run.seed,
          run.robotCount,
          run.chargerCount,
          run.durationTicks,
          metrics.completedCargoItems,
          throughput.toStringAsFixed(4),
          metrics.averageCargoCompletionTime.toStringAsFixed(2),
          metrics.energyPerDelivery.toStringAsFixed(2),
          utilisation.toStringAsFixed(3),
          metrics.routeConflictCount,
        ].join(','),
      );
    }
    await file.writeAsString(buffer.toString());
    return file.path;
  }

  String _safeFileName(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp('(^-|-\$)'), '');
  }

  String _csv(Object? value) {
    final text = '$value';
    if (!text.contains(',') && !text.contains('"')) {
      return text;
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  Database _openDatabase() {
    final database = sqlite3.open(_databaseFile.path);
    database.execute('''
CREATE TABLE IF NOT EXISTS runs (
  id TEXT PRIMARY KEY,
  finished_at TEXT NOT NULL,
  payload TEXT NOT NULL
)
''');
    return database;
  }
}
