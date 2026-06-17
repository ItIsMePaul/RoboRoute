import 'package:flutter/material.dart';

import '../../app/robo_route_controller.dart';
import '../../shared/widgets/app_panel.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.controller,
    super.key,
  });

  final RoboRouteController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Text(
            'Settings',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          AppPanel(
            title: 'Desktop Workspace',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.desktop_windows_rounded),
                  title: Text('Desktop targets'),
                  subtitle: Text('Windows, macOS, and Linux platform shells are included.'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.storage_rounded),
                  title: Text('Local storage'),
                  subtitle: Text('Prototype exports and run summaries use .roboroute_data/.'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.image_rounded),
                  title: Text('Texture plan'),
                  subtitle: Text('Top-down stylized pixel-art atlases at 64x64 source tiles.'),
                ),
                const Divider(),
                Text(
                  controller.notice ?? 'No recent app event.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

