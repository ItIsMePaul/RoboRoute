import 'package:flutter/material.dart';

import '../scenarios/scenario_models.dart';

enum SavedRunStatus {
  completed,
  empty,
}

SavedRunStatus savedRunStatus(SavedRun run) {
  if (run.durationTicks <= 0 && _metricsAreZero(run.metrics)) {
    return SavedRunStatus.empty;
  }
  return SavedRunStatus.completed;
}

bool isComparableRun(SavedRun run) {
  return savedRunStatus(run) == SavedRunStatus.completed;
}

String savedRunStatusLabel(SavedRun run) {
  switch (savedRunStatus(run)) {
    case SavedRunStatus.completed:
      return 'Completed';
    case SavedRunStatus.empty:
      return 'Empty';
  }
}

Color savedRunStatusColor(SavedRun run) {
  switch (savedRunStatus(run)) {
    case SavedRunStatus.completed:
      return const Color(0xff21c89a);
    case SavedRunStatus.empty:
      return const Color(0xfff5a742);
  }
}

String cleanedRunName(SavedRun run) {
  var value = run.scenarioName.trim().replaceAll(RegExp(r'\s+'), ' ');
  value = value.replaceAll(
    RegExp(r'( custom map){2,}', caseSensitive: false),
    ' custom map',
  );
  value = value.replaceAll(
    RegExp(r'^manual basic warehouse$', caseSensitive: false),
    'Manual Warehouse',
  );
  value = value.replaceAll(
    RegExp(r'^balanced seed demo$', caseSensitive: false),
    'Balanced Run',
  );
  return value.isEmpty ? 'Untitled Run' : value;
}

String shortRunName(SavedRun run) {
  final name = cleanedRunName(run);
  if (name.length <= 18) {
    return name;
  }
  return '${name.substring(0, 16)}...';
}

String formatRunDate(DateTime value) {
  final local = value.toLocal();
  final month = const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][local.month - 1];
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$month ${local.day}, ${local.year}  $hour:$minute';
}

String formatRunDuration(int ticks) {
  if (ticks <= 0) {
    return '0 ticks';
  }
  if (ticks < 1000) {
    return '$ticks ticks';
  }
  return '${(ticks / 1000).toStringAsFixed(1)}k ticks';
}

double runUtilisation(SavedRun run) {
  return run.metrics.utilisationFor(run.robotCount, run.durationTicks);
}

String formatPercent(double value) {
  return '${(value * 100).toStringAsFixed(0)}%';
}

String formatOptionalMetric(double? value, {String suffix = '', int digits = 1}) {
  if (value == null) {
    return '-';
  }
  return '${value.toStringAsFixed(digits)}$suffix';
}

double? averageDeliveryMetric(SavedRun run) {
  if (!isComparableRun(run) || run.metrics.completedCargoItems == 0) {
    return null;
  }
  return run.metrics.averageCargoCompletionTime;
}

double? energyPerDeliveryMetric(SavedRun run) {
  if (!isComparableRun(run) || run.metrics.completedCargoItems == 0) {
    return null;
  }
  return run.metrics.energyPerDelivery;
}

bool _metricsAreZero(SimulationMetrics metrics) {
  return metrics.completedCargoItems == 0 &&
      metrics.completedTransportTasks == 0 &&
      metrics.totalTaskWaitingTicks == 0 &&
      metrics.totalCargoCompletionTicks == 0 &&
      metrics.totalTravelledDistance == 0 &&
      metrics.loadedTravelledDistance == 0 &&
      metrics.emptyTravelledDistance == 0 &&
      metrics.totalEnergyConsumed == 0 &&
      metrics.robotIdleTicks == 0 &&
      metrics.robotMovingTicks == 0 &&
      metrics.robotChargingTicks == 0 &&
      metrics.chargerOccupiedTicks == 0 &&
      metrics.chargerQueueTicks == 0 &&
      metrics.energyRejectedTasks == 0 &&
      metrics.routeConflictCount == 0 &&
      metrics.routeReplanningCount == 0 &&
      metrics.urgentCargoCompleted == 0 &&
      metrics.urgentCargoDelayed == 0 &&
      metrics.emergencyBatteryFailures == 0;
}
