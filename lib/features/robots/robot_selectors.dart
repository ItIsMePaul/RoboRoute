import '../scenarios/scenario_models.dart';

class RobotSelectors {
  const RobotSelectors();

  List<Robot> availableRobots(List<Robot> robots) {
    return robots.where((robot) => robot.isAvailable).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  List<Robot> lowBatteryRobots(
    List<Robot> robots,
    EnergyConfig energy,
  ) {
    return robots
        .where((robot) => robot.battery < energy.lowBatteryThreshold)
        .toList()
      ..sort((a, b) => a.battery.compareTo(b.battery));
  }

  Robot? byId(List<Robot> robots, String id) {
    for (final robot in robots) {
      if (robot.id == id) {
        return robot;
      }
    }
    return null;
  }
}

