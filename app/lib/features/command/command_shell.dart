import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../cadet/cadet_shell.dart' show ReadableWidth;
import '../shared/account_actions.dart';
import '../shared/ncc_logo.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Dest('Home', Icons.space_dashboard_outlined, Icons.space_dashboard),
  _Dest('Cadets', Icons.groups_outlined, Icons.groups),
  _Dest('Tests', Icons.quiz_outlined, Icons.quiz),
  _Dest('Calendar', Icons.calendar_month_outlined, Icons.calendar_month),
  _Dest('Announcements', Icons.campaign_outlined, Icons.campaign),
  _Dest('Knowledge base', Icons.library_books_outlined, Icons.library_books),
];

/// Command Center layout: side rail on wide screens; a bottom bar on phones,
/// like the cadet app, so nothing hides behind a menu.
class CommandShell extends ConsumerWidget {
  const CommandShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutBreakpoint;
    void go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

    final title = Text(shell.currentIndex == 0 ? 'Command Center' : _destinations[shell.currentIndex].label);
    final actions = [
      if (user?.role == AppRole.seniorCadet)
        TextButton.icon(
          onPressed: () => context.go(Routes.today),
          icon: const Icon(Icons.person_outline, size: 18),
          label: const Text('Cadet view'),
        ),
      PopupMenuButton<String>(
        tooltip: 'More',
        onSelected: (v) => switch (v) {
          'out' => ref.read(authControllerProvider.notifier).signOut(),
          'delete' => confirmDeleteAccount(context, ref),
          _ => context.go(Routes.knowledge),
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'kb', child: ListTile(leading: Icon(Icons.library_books_outlined), title: Text('Knowledge base'))),
          PopupMenuItem(value: 'out', child: ListTile(leading: Icon(Icons.logout), title: Text('Sign out'))),
          PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.person_remove_outlined), title: Text('Delete account'))),
        ],
      ),
      const SizedBox(width: Space.xs),
    ];

    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            extended: MediaQuery.sizeOf(context).width >= 1100,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: go,
            leading: const Padding(padding: EdgeInsets.symmetric(vertical: Space.lg), child: _RailHeader()),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(
                    icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Scaffold(appBar: AppBar(title: title, actions: [...actions, const Padding(padding: EdgeInsets.only(right: 12), child: NccLogo(height: 36))]), body: ReadableWidth(maxWidth: 1200, child: shell)),
          ),
        ]),
      );
    }

    // Phones: Home, Cadets, Calendar, Tests, Notices (Knowledge base is in ⋮ and on Home).
    const bar = [0, 1, 3, 2, 4];
    final selected = bar.indexOf(shell.currentIndex);
    return Scaffold(
      appBar: AppBar(title: title, actions: actions),
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected < 0 ? 0 : selected,
        onDestinationSelected: (i) => go(bar[i]),
        destinations: [
          for (final i in bar)
            NavigationDestination(
              icon: Icon(_destinations[i].icon),
              selectedIcon: Icon(_destinations[i].selectedIcon),
              label: i == 4 ? 'Notices' : _destinations[i].label,
            ),
        ],
      ),
    );
  }
}

class _RailHeader extends StatelessWidget {
  const _RailHeader();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(Radii.sm)),
        child: Icon(Icons.local_fire_department, color: c.onPrimary, size: 22),
      ),
      const SizedBox(width: Space.sm),
      Text('COMMAND', style: Theme.of(context).textTheme.titleLarge?.copyWith(letterSpacing: 1.5)),
    ]);
  }
}
