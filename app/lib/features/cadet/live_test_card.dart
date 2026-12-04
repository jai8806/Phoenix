import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/test.dart';
import '../../data/providers.dart';
import '../../domain/omr/exam_session.dart';

/// Tests a cadet can sit right now, or a mock about to start: live first.
List<(TestDefinition, bool live)> liveTests(List<TestDefinition> tests, DateTime now) {
  final out = <(TestDefinition, bool)>[];
  for (final t in tests) {
    if (t.isDraft || t.attempted) continue;
    if (t.isOmr) {
      final phase = examPhase(t, now);
      if (phase == ExamPhase.paper || phase == ExamPhase.scanning) out.add((t, true));
      // Published but not started: the waiting room is open.
      if (phase == ExamPhase.waiting && (t.opensAt == null || t.opensAt!.difference(now).inHours < 12)) out.add((t, false));
    } else if (t.isOpen(now) && (t.closesAt != null || (t.opensAt != null && now.difference(t.opensAt!).inDays < 7))) {
      out.add((t, true));
    }
  }
  out.sort((a, b) => a.$2 == b.$2 ? 0 : (a.$2 ? -1 : 1));
  return out;
}

/// On the home page while a test or mock is on: one tap into it. Looks for
/// the ANO's start every 20 seconds while a mock is waiting.
class LiveTestCard extends ConsumerStatefulWidget {
  const LiveTestCard({super.key});

  @override
  ConsumerState<LiveTestCard> createState() => _LiveTestCardState();
}

class _LiveTestCardState extends ConsumerState<LiveTestCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      final now = ref.read(clockProvider)();
      final waiting = liveTests(ref.read(testsProvider), now).any((x) => !x.$2);
      if (waiting) ref.read(testsProvider.notifier).reload();
      setState(() {}); // times and phases move on
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final items = liveTests(ref.watch(testsProvider), now);
    if (items.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final me = ref.watch(authControllerProvider)?.id ?? '';
    return Column(children: [
      for (final (test, live) in items)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Card(
            key: ValueKey('live-${test.id}'),
            color: live ? c.errorContainer : c.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(live ? Icons.sensors : Icons.hourglass_top, size: 18, color: live ? c.error : c.onSecondaryContainer),
                  const SizedBox(width: Space.xs),
                  Text(live ? 'LIVE NOW' : 'STARTING SOON',
                      style: t.labelLarge?.copyWith(
                          color: live ? c.error : c.onSecondaryContainer, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: Space.xs),
                Text(test.title, style: t.titleLarge?.copyWith(color: live ? c.onErrorContainer : c.onSecondaryContainer)),
                const SizedBox(height: Space.xs),
                Text(_details(test, live, now, me),
                    style: t.bodyMedium?.copyWith(color: live ? c.onErrorContainer : c.onSecondaryContainer)),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () => context.push(test.isOmr ? Routes.exam(test.id) : Routes.quiz(test.id)),
                  icon: Icon(live ? Icons.play_arrow : Icons.meeting_room_outlined),
                  label: Text(live ? (test.isOmr ? 'Open exam' : 'Start test') : 'Open the waiting room'),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }

  String _details(TestDefinition t, bool live, DateTime now, String me) {
    final time = DateFormat('h:mm a');
    if (t.isOmr) {
      final set = 'Set ${setFor(me, t.id)}';
      if (!live) return '$set · ${t.questionIds.length} questions. Keep internet ON so the paper downloads before the start.';
      final ends = t.paperEndsAt!;
      return now.isBefore(ends)
          ? '$set · paper ends ${time.format(ends)}'
          : '$set · ${t.rescanUntil != null ? 're-scan allowed' : 'paper over'}: scan and upload your sheet'
              '${t.uploadEndsAt == null ? '' : ' by ${time.format(t.uploadEndsAt!)}'}';
    }
    return '${t.questionIds.length} questions · ${t.durationMinutes} min'
        '${t.closesAt == null ? '' : ' · closes ${time.format(t.closesAt!)}'}';
  }
}
