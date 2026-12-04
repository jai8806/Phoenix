import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/exam/exam_data.dart';
import '../../data/models/test.dart';
import '../../data/providers.dart';
import '../../domain/practice.dart';
import '../shared/widgets.dart';

/// Untimed practice through every question of a subject, chapter or topic.
/// Each answer is checked straight away and remembered, so a cadet can stop
/// any time, come back, and finish the whole set.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, required this.scopeKey, this.mistakesOnly = false});

  final String scopeKey;
  final bool mistakesOnly;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  late final PracticeScope _scope = PracticeScope.parse(widget.scopeKey);
  late bool _mistakes = widget.mistakesOnly;
  List<Question>? _queue;
  int _index = 0;
  int? _chosen;
  int _sessionRight = 0, _sessionDone = 0;

  List<Question> get _pool =>
      practicePool(_scope, ref.read(questionBankProvider), insightsFor(ref.read(certTrackProvider)));

  /// Questions still to do: unanswered ones, or the ones last answered wrong.
  void _build() {
    final progress = ref.read(practiceProgressProvider);
    _queue = [
      for (final q in _pool)
        if (_mistakes ? progress[q.id] == false : !progress.containsKey(q.id)) q,
    ];
    _index = 0;
    _chosen = null;
    _sessionRight = 0;
    _sessionDone = 0;
  }

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _answer(int i) {
    if (_chosen != null) return;
    final q = _queue![_index];
    final right = i == q.correctIndex;
    ref.read(practiceProgressProvider.notifier).record(q.id, right);
    setState(() {
      _chosen = i;
      _sessionDone++;
      if (right) _sessionRight++;
    });
  }

  void _next() => setState(() {
        _index++;
        _chosen = null;
      });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final pool = _pool;
    final stats = PracticeStats.of(pool, ref.watch(practiceProgressProvider));
    final queue = _queue!;
    final finished = _index >= queue.length;
    final title = _scope.kind == 'chapter' ? '${_scope.name} practice' : _scope.name;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Row(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  child: LinearProgressIndicator(
                    value: stats.fraction,
                    minHeight: 8,
                    color: stats.complete ? context.status.success : c.primary,
                    backgroundColor: c.surfaceContainerHighest,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Text('${stats.done}/${stats.total}', style: t.labelMedium),
            ]),
          ),
        ),
      ),
      body: pool.isEmpty
          ? const EmptyState(icon: Icons.quiz_outlined, title: 'No questions here yet',
              message: 'Questions for this section appear when your unit loads them.')
          : finished
              ? _Done(
                  stats: stats,
                  mistakes: _mistakes,
                  sessionDone: _sessionDone,
                  sessionRight: _sessionRight,
                  onMistakes: stats.wrong == 0
                      ? null
                      : () => setState(() {
                            _mistakes = true;
                            _build();
                          }),
                  onContinue: stats.complete
                      ? null
                      : () => setState(() {
                            _mistakes = false;
                            _build();
                          }),
                  onRestart: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Start this section again?'),
                        content: Text('Your answers to all ${pool.length} questions are cleared and you start from the first.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start again')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    ref.read(practiceProgressProvider.notifier).reset(pool.map((q) => q.id));
                    setState(() {
                      _mistakes = false;
                      _build();
                    });
                  },
                )
              : _QuestionView(
                  key: ValueKey(queue[_index].id),
                  question: queue[_index],
                  label: _mistakes
                      ? 'Mistake ${_index + 1} of ${queue.length}'
                      : 'Question ${stats.done + (_chosen == null ? 1 : 0)} of ${stats.total}',
                  chosen: _chosen,
                  onAnswer: _answer,
                  onNext: _next,
                  last: _index == queue.length - 1,
                ),
    );
  }
}

class _QuestionView extends StatelessWidget {
  const _QuestionView({
    super.key,
    required this.question,
    required this.label,
    required this.chosen,
    required this.onAnswer,
    required this.onNext,
    required this.last,
  });

  final Question question;
  final String label;
  final int? chosen;
  final ValueChanged<int> onAnswer;
  final VoidCallback onNext;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final q = question;
    final answered = chosen != null;
    final right = answered && chosen == q.correctIndex;
    final good = context.status.success;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg), children: [
          Text(label.toUpperCase(), style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1)),
          const SizedBox(height: Space.sm),
          Text(q.prompt, style: t.titleMedium?.copyWith(height: 1.35)),
          const SizedBox(height: Space.lg),
          for (final (i, o) in q.options.indexed) ...[
            _Option(
              letter: 'ABCDEF'[i],
              text: o,
              state: !answered
                  ? _OptState.idle
                  : i == q.correctIndex
                      ? _OptState.right
                      : i == chosen
                          ? _OptState.wrong
                          : _OptState.dim,
              onTap: answered ? null : () => onAnswer(i),
            ),
            const SizedBox(height: Space.sm),
          ],
          if (answered) ...[
            const SizedBox(height: Space.xs),
            Row(children: [
              Icon(right ? Icons.check_circle : Icons.cancel, color: right ? good : c.error),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  right ? 'Correct' : 'Answer: ${'ABCDEF'[q.correctIndex]}. ${q.options[q.correctIndex]}',
                  style: t.titleSmall?.copyWith(color: right ? good : c.error),
                ),
              ),
            ]),
            if (q.explanation != null && q.explanation!.trim().isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Text(q.explanation!, style: t.bodyMedium),
            ],
            if (!q.checked) ...[
              const SizedBox(height: Space.sm),
              Text('This answer was set by AI and not yet checked by a senior. Think it is wrong? Tell a senior.',
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ],
          ],
        ]),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: answered ? onNext : null,
              child: Text(!answered ? 'Pick an answer' : (last ? 'Finish' : 'Next')),
            ),
          ),
        ),
      ),
    ]);
  }
}

enum _OptState { idle, right, wrong, dim }

class _Option extends StatelessWidget {
  const _Option({required this.letter, required this.text, required this.state, this.onTap});

  final String letter, text;
  final _OptState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final good = context.status.success;
    final (border, fill) = switch (state) {
      _OptState.right => (good, good.withValues(alpha: 0.12)),
      _OptState.wrong => (c.error, c.error.withValues(alpha: 0.10)),
      _OptState.dim => (c.outlineVariant, Colors.transparent),
      _OptState.idle => (c.outlineVariant, c.surface),
    };
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(color: border, width: state == _OptState.idle || state == _OptState.dim ? 1 : 2),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
          child: Row(children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: state == _OptState.right
                  ? good
                  : state == _OptState.wrong
                      ? c.error
                      : c.surfaceContainerHighest,
              child: Text(letter,
                  style: t.labelMedium?.copyWith(
                      color: state == _OptState.right || state == _OptState.wrong ? Colors.white : c.onSurfaceVariant)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(text,
                  style: t.bodyLarge?.copyWith(color: state == _OptState.dim ? c.onSurfaceVariant : null)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({
    required this.stats,
    required this.mistakes,
    required this.sessionDone,
    required this.sessionRight,
    required this.onMistakes,
    required this.onContinue,
    required this.onRestart,
  });

  final PracticeStats stats;
  final bool mistakes;
  final int sessionDone, sessionRight;
  final VoidCallback? onMistakes, onContinue;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final good = context.status.success;
    final complete = stats.complete;
    return ListView(padding: const EdgeInsets.all(Space.xl), children: [
      const SizedBox(height: Space.lg),
      Center(
        child: SizedBox(
          width: 120,
          height: 120,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: stats.fraction,
                strokeWidth: 10,
                color: complete ? good : c.primary,
                backgroundColor: c.surfaceContainerHighest,
              ),
            ),
            complete
                ? Icon(Icons.check_rounded, size: 56, color: good)
                : Text('${(stats.fraction * 100).round()}%', style: t.headlineSmall),
          ]),
        ),
      ),
      const SizedBox(height: Space.lg),
      Text(
        complete ? 'Section completed' : (mistakes ? 'Mistakes done' : 'Nothing left in this run'),
        textAlign: TextAlign.center,
        style: t.headlineSmall,
      ),
      const SizedBox(height: Space.xs),
      Text(
        '${stats.done} of ${stats.total} done · ${stats.rightPercent}% right overall'
        '${sessionDone > 0 ? '\nThis sitting: $sessionRight of $sessionDone right' : ''}',
        textAlign: TextAlign.center,
        style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
      ),
      const SizedBox(height: Space.xl),
      if (onContinue != null) ...[
        FilledButton.icon(onPressed: onContinue, icon: const Icon(Icons.play_arrow), label: Text('Continue · ${stats.left} left')),
        const SizedBox(height: Space.sm),
      ],
      if (onMistakes != null) ...[
        (onContinue == null ? FilledButton.icon : OutlinedButton.icon)(
          onPressed: onMistakes,
          icon: const Icon(Icons.replay),
          label: Text('Practise my ${stats.wrong} mistake${stats.wrong == 1 ? '' : 's'}'),
        ),
        const SizedBox(height: Space.sm),
      ],
      TextButton.icon(onPressed: onRestart, icon: const Icon(Icons.restart_alt), label: const Text('Start this section again')),
      TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back')),
    ]);
  }
}
