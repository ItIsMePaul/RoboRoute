import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../features/persistence/local_persistence_service.dart';
import '../features/scenarios/manual_scenario_templates.dart';
import '../features/scenarios/scenario_generator.dart';
import '../features/scenarios/scenario_models.dart';
import '../features/simulation/simulation_engine.dart';

enum AppSection {
  dashboard,
  scenarios,
  runHistory,
  comparison,
  settings,
}

class RoboRouteController extends ChangeNotifier {
  RoboRouteController({
    ScenarioGenerator? scenarioGenerator,
    SimulationEngine? simulationEngine,
    LocalPersistenceService? persistenceService,
  })  : _scenarioGenerator = scenarioGenerator ?? ScenarioGenerator(),
        _simulationEngine = simulationEngine ?? SimulationEngine(),
        _persistenceService = persistenceService ?? LocalPersistenceService() {
    createManualScenario(
      config: ScenarioConfig.defaults().copyWith(
        name: 'Manual basic warehouse',
        width: 30,
        height: 20,
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      ),
      layout: createBasicExampleWarehouseLayout(30, 20),
    );
    _loadRuns();
  }

  final ScenarioGenerator _scenarioGenerator;
  final SimulationEngine _simulationEngine;
  final LocalPersistenceService _persistenceService;

  Timer? _timer;

  AppSection section = AppSection.dashboard;
  ScenarioConfig config = ScenarioConfig.defaults();
  late WarehouseScenario scenario;
  late SimulationState simulation;
  List<SavedRun> savedRuns = [];
  Set<String> comparisonRunIds = {};
  String? lastExportPath;
  String? notice;

  bool get isRunning => simulation.isRunning;

  void setSection(AppSection value) {
    section = value;
    notifyListeners();
  }

  void compareRuns(Iterable<String> runIds) {
    comparisonRunIds = runIds.toSet();
    section = AppSection.comparison;
    notifyListeners();
  }

  void clearComparedRuns() {
    comparisonRunIds = {};
    notifyListeners();
  }

  void updateConfig(ScenarioConfig value) {
    config = value;
    notifyListeners();
  }

  void regenerateScenario() {
    pause();
    scenario = _scenarioGenerator.generate(config);
    simulation = _simulationEngine.initialState(scenario);
    notice = 'Generated ${scenario.config.name} with seed ${scenario.config.seed}.';
    notifyListeners();
  }

  void replaySeed() {
    regenerateScenario();
  }

  void createManualScenario({
    required ScenarioConfig config,
    required WarehouseLayout layout,
  }) {
    pause();
    scenario = _scenarioGenerator.buildEditedScenario(
      config: config.copyWith(
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      ),
      layout: layout,
    );
    this.config = scenario.config;
    simulation = _simulationEngine.initialState(scenario);
    notice = 'Loaded manual scenario ${scenario.config.name}.';
    notifyListeners();
  }

  void applyEditedLayout(WarehouseLayout layout) {
    pause();
    scenario = _scenarioGenerator.buildEditedScenario(
      config: config,
      layout: layout,
    );
    config = scenario.config;
    simulation = _simulationEngine.initialState(scenario);
    notice =
        'Applied custom map with ${scenario.layout.parkingPoints.length} robot bases.';
    notifyListeners();
  }

  void runManualScenario({
    required ScenarioConfig config,
    required WarehouseLayout layout,
  }) {
    createManualScenario(config: config, layout: layout);
    setSection(AppSection.dashboard);
    start();
  }

  void start() {
    if (simulation.isRunning) {
      return;
    }
    simulation = simulation.copyWith(isRunning: true);
    _timer?.cancel();
    final intervalMs = (650 / config.simulationSpeed.clamp(1, 16)).round();
    _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) => step());
    notifyListeners();
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    if (_hasSimulation) {
      simulation = simulation.copyWith(isRunning: false);
    }
    notifyListeners();
  }

  void stop() {
    pause();
    simulation = simulation.copyWith(isRunning: false);
    notifyListeners();
  }

  void reset() {
    pause();
    simulation = _simulationEngine.initialState(scenario);
    notifyListeners();
  }

  void step() {
    simulation = _simulationEngine.advance(simulation);
    if (!simulation.isRunning) {
      _timer?.cancel();
      _timer = null;
    }
    notifyListeners();
  }

  void selectRobot(String? robotId) {
    simulation = simulation.copyWith(selectedRobotId: robotId);
    notifyListeners();
  }

  void toggleRoutes(bool value) {
    simulation = simulation.copyWith(showRoutes: value);
    notifyListeners();
  }

  void toggleReservations(bool value) {
    simulation = simulation.copyWith(showReservations: value);
    notifyListeners();
  }

  void toggleBattery(bool value) {
    simulation = simulation.copyWith(showBattery: value);
    notifyListeners();
  }

  void toggleStationQueues(bool value) {
    simulation = simulation.copyWith(showStationQueues: value);
    notifyListeners();
  }

  Future<void> saveCurrentRun() async {
    final run = SavedRun(
      id: 'run-${DateTime.now().millisecondsSinceEpoch}',
      scenarioName: scenario.config.name,
      seed: scenario.config.seed,
      finishedAt: DateTime.now(),
      durationTicks: simulation.tick,
      robotCount: scenario.config.robotCount,
      chargerCount: scenario.config.chargerCount,
      metrics: simulation.metrics,
    );
    savedRuns = [run, ...savedRuns].take(24).toList();
    await _persistenceService.saveRuns(savedRuns);
    lastExportPath = await _persistenceService.saveRunSummary(run);
    notice = 'Saved run summary to $lastExportPath';
    notifyListeners();
  }

  Future<void> exportScenario() async {
    lastExportPath = await _persistenceService.saveScenarioExport(scenario);
    notice = 'Exported scenario JSON to $lastExportPath';
    notifyListeners();
  }

  Future<void> exportDraftScenario({
    required ScenarioConfig config,
    required WarehouseLayout layout,
  }) async {
    final draft = _scenarioGenerator.buildEditedScenario(
      config: config.copyWith(
        shelfDensity: 0,
        temporaryObstacleProbability: 0,
      ),
      layout: layout,
    );
    lastExportPath = await _persistenceService.saveScenarioExport(draft);
    notice = 'Exported manual scenario JSON to $lastExportPath';
    notifyListeners();
  }

  Future<void> exportComparisonCsv({Iterable<String>? runIds}) async {
    final selectedIds = runIds?.toSet();
    final runs = selectedIds == null
        ? savedRuns
        : savedRuns
            .where((run) => selectedIds.contains(run.id))
            .toList(growable: false);
    lastExportPath = await _persistenceService.exportRunsCsv(runs);
    notice = 'Exported comparison CSV to $lastExportPath';
    notifyListeners();
  }

  Future<void> deleteSavedRuns(Set<String> runIds) async {
    if (runIds.isEmpty) {
      return;
    }
    savedRuns = savedRuns
        .where((run) => !runIds.contains(run.id))
        .toList(growable: false);
    comparisonRunIds = comparisonRunIds
        .where((runId) => !runIds.contains(runId))
        .toSet();
    await _persistenceService.saveRuns(savedRuns);
    notice = 'Deleted ${runIds.length} saved run${runIds.length == 1 ? '' : 's'}.';
    notifyListeners();
  }

  Future<void> importScenarioJson(String jsonText) async {
    final decoded = jsonDecode(jsonText) as Map<String, Object?>;
    scenario = WarehouseScenario.fromJson(decoded);
    config = scenario.config;
    simulation = _simulationEngine.initialState(scenario);
    notice = 'Imported scenario ${scenario.config.name}.';
    notifyListeners();
  }

  Future<void> _loadRuns() async {
    savedRuns = await _persistenceService.loadRuns();
    notifyListeners();
  }

  bool get _hasSimulation {
    try {
      simulation;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
