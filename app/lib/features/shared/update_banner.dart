import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/tokens.dart';
import '../../data/app_update.dart';

/// Wraps the whole app: looks for a newer Android build when the app comes
/// back to the screen and every 15 minutes (Android keeps apps running for
/// days, so checking only at start missed most updates), and shows the
/// update strip under every screen except an exam in progress.
class UpdateWatcher extends ConsumerStatefulWidget {
  const UpdateWatcher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends ConsumerState<UpdateWatcher> with WidgetsBindingObserver {
  Timer? _timer;
  late final GoRouter _router = ref.read(routerProvider);
  bool _refreshQueued = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => _recheck());
    _router.routerDelegate.addListener(_routeChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.routerDelegate.removeListener(_routeChanged);
    _timer?.cancel();
    super.dispose();
  }

  // The router can announce a new page in the middle of a frame; look again after it.
  void _routeChanged() {
    if (_refreshQueued) return;
    _refreshQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshQueued = false;
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recheck(); // one tiny download
  }

  void _recheck() => ref.invalidate(appUpdateProvider);

  @override
  Widget build(BuildContext context) {
    String path = '';
    try {
      path = _router.state.uri.path; // the page on top, including pushed ones
    } catch (_) {} // no page yet
    // Never pull a cadet out of an exam or a test to install something.
    final inExam = path.startsWith('/exam/') || path.startsWith('/quiz/');
    final show = !inExam && ref.watch(appUpdateProvider).value != null;
    // The same shape either way, so the pages underneath keep their state.
    return Column(children: [
      // With the strip on the phone's bottom bar, the page above doesn't pad for it.
      Expanded(child: MediaQuery.removePadding(context: context, removeBottom: show, child: widget.child)),
      if (show) const UpdateStrip(),
    ]);
  }
}

/// "Phoenix 0.33.0 is available · Update", at the foot of every screen.
class UpdateStrip extends ConsumerWidget {
  const UpdateStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(appUpdateProvider).value;
    if (update == null) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Material(
      color: c.primaryContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
          child: Row(children: [
            Icon(Icons.system_update, color: c.onPrimaryContainer),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Phoenix ${update.version} is available',
                    style: t.titleSmall?.copyWith(color: c.onPrimaryContainer)),
                Text('Tap Update, open the downloaded file, tap Install. Your account stays.',
                    style: t.bodySmall?.copyWith(color: c.onPrimaryContainer)),
              ]),
            ),
            const SizedBox(width: Space.sm),
            FilledButton(
              onPressed: () => launchUrl(Uri.parse(update.apkUrl), mode: LaunchMode.externalApplication),
              child: const Text('Update'),
            ),
          ]),
        ),
      ),
    );
  }
}
