import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';

/// Cadet layout: a bottom bar on phones; on laptops and tablets a side rail
/// with the content kept to a readable width.
class CadetShell extends StatelessWidget {
  const CadetShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.today_outlined, Icons.today, 'Today'),
    (Icons.menu_book_outlined, Icons.menu_book, 'Learn'),
    (Icons.chat_bubble_outline, Icons.chat_bubble, 'Ustaad'),
    (Icons.edit_note_outlined, Icons.edit_note, 'Diary'),
    (Icons.person_outline, Icons.person, 'Me'),
  ];

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= wideLayoutBreakpoint) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            extended: width >= 1100,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            labelType: width >= 1100 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            destinations: [
              for (final (icon, selected, label) in _items)
                NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: ReadableWidth(child: shell)),
        ]),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        destinations: [
          for (final (icon, selected, label) in _items)
            NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
        ],
        onDestinationSelected: _go,
      ),
    );
  }
}

/// Keeps a screen's content to a comfortable reading width on wide screens.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 960});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}
