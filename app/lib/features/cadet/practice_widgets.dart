import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/exam/exam_data.dart';
import '../../data/providers.dart';
import '../../domain/practice.dart';

/// Progress through every question of [scope], on this device.
final practiceStatsProvider = Provider.family<PracticeStats, String>((ref, key) {
  final pool = practicePool(PracticeScope.parse(key), ref.watch(questionBankProvider), insightsFor(ref.watch(certTrackProvider)));
  return PracticeStats.of(pool, ref.watch(practiceProgressProvider));
});

/// A ring that fills as questions are done; a tick when complete.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.stats, this.size = 44, this.stroke = 5, this.showPercent = true});

  final PracticeStats stats;
  final double size, stroke;
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final good = context.status.success;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: stats.fraction,
            strokeWidth: stroke,
            color: stats.complete ? good : c.primary,
            backgroundColor: c.surfaceContainerHighest,
          ),
        ),
        if (stats.complete)
          Icon(Icons.check_rounded, size: size * 0.5, color: good)
        else if (showPercent)
          Text('${(stats.fraction * 100).round()}%',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: size * 0.24, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// "Practise all 144" / "87 of 144 done" with Start, Continue or Mistakes.
class PracticeCard extends ConsumerWidget {
  const PracticeCard({super.key, required this.scope, this.noun = 'questions'});

  final PracticeScope scope;
  final String noun;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final s = ref.watch(practiceStatsProvider(scope.key));
    if (s.total == 0) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.quiz_outlined),
          title: const Text('No practice questions yet'),
          subtitle: const Text('They appear here when your unit loads them.'),
        ),
      );
    }
    final (headline, detail) = s.complete
        ? ('Completed', '${s.total} of ${s.total} done · ${s.rightPercent}% right')
        : s.done == 0
            ? ('Practise all ${s.total} $noun', 'Untimed · see the answer after each one · stop any time')
            : ('${s.done} of ${s.total} done', '${s.rightPercent}% right so far · ${s.left} left');
    void go({bool mistakes = false}) => context.push(Routes.practice(scope.key, mistakes: mistakes));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ProgressRing(stats: s, size: 56, stroke: 6),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(headline, style: t.titleMedium?.copyWith(color: s.complete ? context.status.success : null)),
                const SizedBox(height: 2),
                Text(detail, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ]),
            ),
          ]),
          const SizedBox(height: Space.md),
          if (!s.complete)
            FilledButton.icon(
              onPressed: () => go(),
              icon: const Icon(Icons.play_arrow),
              label: Text(s.done == 0 ? 'Start' : 'Continue · ${s.left} left'),
            ),
          if (s.wrong > 0) ...[
            if (!s.complete) const SizedBox(height: Space.xs),
            (s.complete ? FilledButton.icon : OutlinedButton.icon)(
              onPressed: () => go(mistakes: true),
              icon: const Icon(Icons.replay),
              label: Text('Practise my ${s.wrong} mistake${s.wrong == 1 ? '' : 's'}'),
            ),
          ],
          if (s.complete && s.wrong == 0)
            OutlinedButton.icon(onPressed: () => go(), icon: const Icon(Icons.restart_alt), label: const Text('Practise again')),
        ]),
      ),
    );
  }
}
