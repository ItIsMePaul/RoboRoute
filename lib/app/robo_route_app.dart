import 'package:flutter/material.dart';

import '../features/comparison/comparison_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/run_history/run_history_screen.dart';
import '../features/scenarios/scenario_builder_screen.dart';
import '../features/settings/settings_screen.dart';
import 'app_theme.dart';
import 'robo_route_controller.dart';

class RoboRouteApp extends StatefulWidget {
  const RoboRouteApp({super.key});

  @override
  State<RoboRouteApp> createState() => _RoboRouteAppState();
}

class _RoboRouteAppState extends State<RoboRouteApp> {
  late final RoboRouteController controller;

  @override
  void initState() {
    super.initState();
    controller = RoboRouteController();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'RoboRoute',
          theme: buildRoboRouteTheme(),
          home: _AppShell(controller: controller),
        );
      },
    );
  }
}

class _AppShell extends StatefulWidget {
  const _AppShell({required this.controller});

  final RoboRouteController controller;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  bool _navigationExpanded = false;

  void _toggleNavigation() {
    setState(() => _navigationExpanded = !_navigationExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final sidebarDuration = disableAnimations
        ? Duration.zero
        : Duration(milliseconds: _navigationExpanded ? 215 : 175);

    return Scaffold(
      body: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            children: [
              _AppSidebar(
                expanded: _navigationExpanded,
                controller: widget.controller,
                animationDuration: sidebarDuration,
              ),
              VerticalDivider(
                width: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              Expanded(child: _SelectedSection(controller: widget.controller)),
            ],
          ),
          AnimatedPositioned(
            duration: sidebarDuration,
            curve: Curves.easeOutCubic,
            top: _sidebarToggleTop,
            left: _sidebarToggleLeft(_navigationExpanded),
            child: SidebarToggleButton(
              isExpanded: _navigationExpanded,
              onPressed: _toggleNavigation,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedSection extends StatelessWidget {
  const _SelectedSection({required this.controller});

  final RoboRouteController controller;

  @override
  Widget build(BuildContext context) {
    return switch (controller.section) {
      AppSection.dashboard => DashboardScreen(controller: controller),
      AppSection.scenarios => ScenarioBuilderScreen(controller: controller),
      AppSection.runHistory => RunHistoryScreen(controller: controller),
      AppSection.comparison => ComparisonScreen(controller: controller),
      AppSection.settings => SettingsScreen(controller: controller),
    };
  }
}

const _sidebarCollapsedWidth = 72.0;
const _sidebarExpandedWidth = 260.0;
const _sidebarSurface = Color(0xff0d1418);
const _sidebarActive = Color(0xff24313a);
const _sidebarAccent = Color(0xff8fa1ad);
const _sidebarPrimaryText = Color(0xffedf3f6);
const _sidebarSecondaryText = Color(0xff8f9da5);
const _sidebarToggleInteractiveSize = 40.0;
const _sidebarToggleCollapsedOverlap = 10.0;
const _sidebarToggleExpandedRightOffset = 16.0;
const _sidebarToggleTop = 22.0;

double _sidebarToggleLeft(bool expanded) {
  final sidebarWidth =
      expanded ? _sidebarExpandedWidth : _sidebarCollapsedWidth;
  return expanded
      ? sidebarWidth -
          _sidebarToggleExpandedRightOffset -
          _sidebarToggleInteractiveSize
      : sidebarWidth -
          _sidebarToggleInteractiveSize +
          _sidebarToggleCollapsedOverlap;
}

const _workspaceItems = [
  _SidebarItemData(
    section: AppSection.dashboard,
    icon: Icons.dashboard_rounded,
    label: 'Dashboard',
  ),
  _SidebarItemData(
    section: AppSection.scenarios,
    icon: Icons.tune_rounded,
    label: 'Scenarios',
  ),
];

const _insightItems = [
  _SidebarItemData(
    section: AppSection.runHistory,
    icon: Icons.history_rounded,
    label: 'Run History',
  ),
  _SidebarItemData(
    section: AppSection.comparison,
    icon: Icons.insights_rounded,
    label: 'Compare',
  ),
];

const _utilityItems = [
  _SidebarItemData(
    section: AppSection.settings,
    icon: Icons.settings_rounded,
    label: 'Settings',
  ),
];

class _AppSidebar extends StatelessWidget {
  const _AppSidebar({
    required this.expanded,
    required this.controller,
    required this.animationDuration,
  });

  final bool expanded;
  final RoboRouteController controller;
  final Duration animationDuration;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: animationDuration,
      curve: Curves.easeOutCubic,
      width: expanded ? _sidebarExpandedWidth : _sidebarCollapsedWidth,
      color: _sidebarSurface,
      child: Column(
        children: [
          _SidebarHeader(
            expanded: expanded,
            animationDuration: animationDuration,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              children: [
                _SidebarSection(
                  title: 'Workspace',
                  expanded: expanded,
                  selected: controller.section,
                  items: _workspaceItems,
                  counterFor: _counterFor,
                  onSelected: controller.setSection,
                ),
                _SidebarSection(
                  title: 'Insights',
                  expanded: expanded,
                  selected: controller.section,
                  items: _insightItems,
                  counterFor: _counterFor,
                  onSelected: controller.setSection,
                ),
              ],
            ),
          ),
          _SidebarStatus(
            expanded: expanded,
            label: controller.isRunning ? 'Simulation live' : 'Simulation idle',
            detail: '${controller.simulation.robots.length} robots',
            active: controller.isRunning,
          ),
          _SidebarSection(
            expanded: expanded,
            selected: controller.section,
            items: _utilityItems,
            counterFor: _counterFor,
            onSelected: controller.setSection,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  String? _counterFor(AppSection _) {
    return null;
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader({
    required this.expanded,
    required this.animationDuration,
  });

  final bool expanded;
  final Duration animationDuration;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedPositioned(
            duration: animationDuration,
            curve: Curves.easeOutCubic,
            left: expanded ? 13 : 7,
            top: expanded ? 18 : 25,
            child: _BrandMark(size: expanded ? 46 : 34),
          ),
          if (expanded)
            Positioned(
              left: _sidebarCollapsedWidth,
              top: 27,
              right: 58,
              child: _SidebarReveal(
                expanded: expanded,
                logoTiming: true,
                child: Text(
                  'RoboRoute',
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: _sidebarPrimaryText,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SidebarSection extends StatelessWidget {
  const _SidebarSection({
    required this.expanded,
    required this.selected,
    required this.items,
    required this.counterFor,
    required this.onSelected,
    this.title,
  });

  final String? title;
  final bool expanded;
  final AppSection selected;
  final List<_SidebarItemData> items;
  final String? Function(AppSection section) counterFor;
  final ValueChanged<AppSection> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (expanded)
            SizedBox(
              height: title == null ? 8 : 24,
              child: title == null
                  ? null
                  : Padding(
                      padding:
                          const EdgeInsets.only(left: _sidebarCollapsedWidth),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _SidebarReveal(
                          expanded: expanded,
                          child: Text(
                            title!.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: _sidebarSecondaryText,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                ),
                          ),
                        ),
                      ),
                    ),
            )
          else
            const SizedBox(height: 6),
          for (final item in items)
            _SidebarItem(
              data: item,
              expanded: expanded,
              selected: item.section == selected,
              counter: counterFor(item.section),
              onSelected: onSelected,
            ),
        ],
      ),
    );
  }
}

class _SidebarItemData {
  const _SidebarItemData({
    required this.section,
    required this.icon,
    required this.label,
  });

  final AppSection section;
  final IconData icon;
  final String label;
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.data,
    required this.expanded,
    required this.selected,
    required this.counter,
    required this.onSelected,
  });

  final _SidebarItemData data;
  final bool expanded;
  final bool selected;
  final String? counter;
  final ValueChanged<AppSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final item = SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showExpandedContent =
                expanded && constraints.maxWidth >= 96;
            return Stack(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: expanded ? double.infinity : 48,
                  decoration: BoxDecoration(
                    color: selected ? _sidebarActive : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                if (showExpandedContent)
                  Row(
                    children: [
                      _SidebarItemIcon(data: data, selected: selected),
                      Expanded(
                        child: _SidebarReveal(
                          expanded: showExpandedContent,
                          child: Text(
                            data.label,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: selected
                                      ? _sidebarPrimaryText
                                      : const Color(0xffc6d0d6),
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  letterSpacing: 0,
                                ),
                          ),
                        ),
                      ),
                      if (counter != null)
                        _SidebarReveal(
                          expanded: showExpandedContent,
                          child: _SidebarCounter(value: counter!),
                        ),
                      const SizedBox(width: 12),
                    ],
                  )
                else
                  _SidebarItemIcon(data: data, selected: selected),
              ],
            );
          },
        ),
      ),
    );

    final button = InkWell(
      borderRadius: BorderRadius.circular(10),
      hoverColor: Colors.white.withValues(alpha: 0.04),
      onTap: () => onSelected(data.section),
      child: item,
    );

    if (expanded) {
      return button;
    }

    return Tooltip(
      message: data.label,
      preferBelow: false,
      child: button,
    );
  }
}

class _SidebarItemIcon extends StatelessWidget {
  const _SidebarItemIcon({required this.data, required this.selected});

  final _SidebarItemData data;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      child: Center(
        child: Icon(
          data.icon,
          size: 21,
          color: selected
              ? _sidebarPrimaryText
              : _sidebarAccent.withValues(alpha: 0.78),
        ),
      ),
    );
  }
}

class _SidebarCounter extends StatelessWidget {
  const _SidebarCounter({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: const Color(0xffb8c4ca),
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
      ),
    );
  }
}

class _SidebarReveal extends StatelessWidget {
  const _SidebarReveal({
    required this.expanded,
    required this.child,
    this.logoTiming = false,
  });

  final bool expanded;
  final Widget child;
  final bool logoTiming;

  @override
  Widget build(BuildContext context) {
    final duration = Duration(milliseconds: expanded ? 190 : 95);
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: expanded ? -6 : 0, end: expanded ? 0 : -6),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, offset, child) {
          return Transform.translate(
            offset: Offset(offset, 0),
            child: AnimatedOpacity(
              opacity: expanded ? 1 : 0,
              duration: Duration(milliseconds: expanded
                  ? (logoTiming ? 220 : 165)
                  : 85),
              curve: Curves.easeOutCubic,
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        child: child,
      ),
    );
  }
}

class SidebarToggleButton extends StatelessWidget {
  const SidebarToggleButton({
    super.key,
    required this.isExpanded,
    required this.onPressed,
  });

  final bool isExpanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final iconDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 90);
    final tooltip = isExpanded ? 'Collapse sidebar' : 'Expand sidebar';

    return Semantics(
      label: tooltip,
      button: true,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: AnimatedSwitcher(
          duration: iconDuration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeOutCubic,
          child: Icon(
            isExpanded
                ? Icons.keyboard_arrow_left_rounded
                : Icons.keyboard_arrow_right_rounded,
            key: ValueKey(isExpanded),
            size: 20,
          ),
        ),
        style: ButtonStyle(
          fixedSize: const WidgetStatePropertyAll(
            Size.square(_sidebarToggleInteractiveSize),
          ),
          minimumSize: const WidgetStatePropertyAll(
            Size.square(_sidebarToggleInteractiveSize),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return const Color(0xff1d2931);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return const Color(0xff24313a);
            }
            return const Color(0xff18232b);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return const Color(0xffe8edf2);
            }
            return const Color(0xffa9b7c0);
          }),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return const BorderSide(color: Color(0xff13c8a3), width: 2);
            }
            return const BorderSide(color: Color(0xff26343d));
          }),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          animationDuration: iconDuration,
        ),
      ),
    );
  }
}

class _SidebarStatus extends StatelessWidget {
  const _SidebarStatus({
    required this.expanded,
    required this.label,
    required this.detail,
    required this.active,
  });

  final bool expanded;
  final String label;
  final String detail;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (!expanded) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 76,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: _SidebarReveal(
          expanded: expanded,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xff121b20),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xff43c78a)
                        : const Color(0xffd19a48),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: _sidebarPrimaryText,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(
                              color: _sidebarSecondaryText,
                              letterSpacing: 0,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'RoboRoute',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset(
          'assets/branding/roboroute_logo_mark_transparent.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}
