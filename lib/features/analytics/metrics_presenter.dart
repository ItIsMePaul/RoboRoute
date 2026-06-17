import '../scenarios/scenario_models.dart';

class MetricsPresenter {
  const MetricsPresenter();

  String throughputLabel(SimulationState state) {
    return state.metrics.completedCargoItems.toString();
  }

  String averageDeliveryLabel(SimulationMetrics metrics) {
    return '${metrics.averageCargoCompletionTime.toStringAsFixed(1)} ticks';
  }

  String energyPerDeliveryLabel(SimulationMetrics metrics) {
    return metrics.energyPerDelivery.toStringAsFixed(2);
  }

  String utilisationLabel(SimulationState state) {
    final utilisation = state.metrics.utilisationFor(
      state.scenario.config.robotCount,
      state.tick,
    );
    return '${(utilisation * 100).toStringAsFixed(0)}%';
  }
}

