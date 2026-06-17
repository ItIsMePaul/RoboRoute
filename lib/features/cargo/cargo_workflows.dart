import '../scenarios/scenario_models.dart';

class CargoWorkflowRules {
  const CargoWorkflowRules();

  List<StationType> stagesFor(CargoWorkflow workflow) {
    return switch (workflow) {
      CargoWorkflow.standard => const [
          StationType.inbound,
          StationType.storage,
          StationType.packing,
          StationType.outbound,
        ],
      CargoWorkflow.urgent => const [
          StationType.inbound,
          StationType.packing,
          StationType.outbound,
        ],
      CargoWorkflow.storageOnly => const [
          StationType.inbound,
          StationType.storage,
        ],
    };
  }

  int priorityWeight(CargoPriority priority) {
    return priority == CargoPriority.urgent ? 650 : 280;
  }
}

