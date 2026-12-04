import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/test.dart';
import '../../data/providers.dart';
import '../../domain/hosted_tests.dart';
import '../shared/widgets.dart';
import 'tests_screen.dart';
import 'package:printing/printing.dart';
import '../../domain/omr/exam_pattern.dart';
import '../omr/omr_sheet_pdf.dart';
import '../../data/unit_repository.dart';

/// The questions and attempts behind one test's results.
final testReportProvider = FutureProvider.autoDispose.family<TestReport?, String>((ref, testId) async {
  TestDefinition? test;
  for (final t in ref.watch(testsProvider)) {
    if (t.id == testId) test = t;
  }
  if (test == null) return null;
  final repo = ref.watch(unitRepositoryProvider);
  if (repo == null) {
    // Sample mode has no submissions to show.
    final ids = test.questionIds.toSet();
    final questions = ref.read(questionBankProvider).where((q) => ids.contains(q.id)).toList();
    return summarizeAttempts(questions: questions, attempts: const [], marking: test.marking);
  }
  final results = await Future.wait([repo.testQuestions(testId), repo.testAttempts(testId)]);
  return summarizeAttempts(
    questions: results[0] as List<Question>,
    attempts: results[1] as List<AttemptRecord>,
    marking: test.marking,
  );
});

class TestResultsScreen extends ConsumerWidget {
  const TestResultsScreen({super.key, required this.testId});

  final String testId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    TestDefinition? test;
    for (final t in ref.watch(testsProvider)) {
      if (t.id == testId) test = t;
    }
    final report = ref.watch(testReportProvider(testId));
    final members = ref.watch(membersProvider);
    final now = ref.watch(clockProvider)();

    return Scaffold(
      appBar: AppBar(
        title: Text(test?.title ?? 'Results'),
        actions: [
          IconButton(
            tooltip: 'Refresh results',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(testReportProvider(testId)),
          ),
        ],
      ),
      body: test == null
          ? const EmptyState(icon: Icons.search_off, title: 'Test not found', message: 'It may have been deleted.')
          : report.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyState(icon: Icons.cloud_off, title: "Couldn't load the results", message: '$e'),
              data: (r) => r == null
                  ? const EmptyState(icon: Icons.search_off, title: 'Test not found', message: 'It may have been deleted.')
                  : _ReportBody(test: test!, report: r, cadets: members.where((m) => !m.role.isAno).length, now: now),
            ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.test, required this.report, required this.cadets, required this.now});

  final TestDefinition test;
  final TestReport report;
  final int cadets;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    String pct(double score) => '${report.percent(score).round()}%';

    return PageBody(children: [
      if (test.isOmr) ...[_OmrControls(test: test, now: now), const SizedBox(height: Space.lg)],
      if (!test.isOmr && test.closesAt != null) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: Consumer(
            builder: (context, ref, _) => OutlinedButton.icon(
              onPressed: () => giveExtraTime(context, ref, test, paper: false),
              icon: const Icon(Icons.more_time),
              label: const Text('Extend the deadline'),
            ),
          ),
        ),
        const SizedBox(height: Space.md),
      ],
      Text(
        [
          testStatus(test, now),
          '${test.questionIds.length} questions',
          '${fmtMarks(report.maxScore)} marks',
          '+${fmtMarks(test.marking.correct)} / −${fmtMarks(test.marking.wrong)}',
        ].join(' · '),
        style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
      ),
      const SizedBox(height: Space.lg),
      TileGrid(minTileWidth: 150, children: [
        StatTile(
          label: 'Submitted',
          value: cadets == 0 ? '${report.attempts.length}' : '${report.attempts.length} / $cadets',
          icon: Icons.how_to_reg_outlined,
        ),
        StatTile(label: 'Average', value: report.isEmpty ? '—' : pct(report.average), icon: Icons.functions),
        StatTile(label: 'Highest', value: report.isEmpty ? '—' : pct(report.highest), icon: Icons.emoji_events_outlined),
        StatTile(label: 'Lowest', value: report.isEmpty ? '—' : pct(report.lowest), icon: Icons.trending_down),
      ]),
      if (report.isEmpty) ...[
        const SizedBox(height: Space.xl),
        const EmptyState(
          icon: Icons.hourglass_empty,
          title: 'No submissions yet',
          message: 'Results appear here as cadets submit. Pull the refresh button to check again.',
        ),
      ] else ...[
        const SectionHeader('Weak subjects across the unit'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(children: [
              for (final s in report.bySubject) _AccuracyRow(label: s.subject, accuracy: s.accuracy),
            ]),
          ),
        ),
        const SectionHeader('Most missed questions'),
        ListCard(children: [
          for (final q in report.hardest)
            ListTile(
              title: Text(q.question.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('Answer: ${q.question.options[q.question.correctIndex]} · ${q.question.subject}'),
              trailing: Text('${(q.accuracy * 100).round()}% right', style: t.labelMedium),
            ),
        ]),
        const SectionHeader('Scores'),
        ListCard(children: [
          for (final (i, a) in report.attempts.indexed)
            ListTile(
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: c.surfaceContainerHigh,
                child: Text('${i + 1}', style: t.labelMedium),
              ),
              title: Text(a.cadetName),
              subtitle: Text([
                if (a.submittedAt != null) DateFormat('d MMM, h:mm a').format(a.submittedAt!),
                if (a.setLabel != null) 'Set ${a.setLabel}',
                if (a.focusLost > 0) 'left the app ${a.focusLost}×',
                if (a.wentOnline > 0) 'went online ${a.wentOnline}×',
                if (a.awaySeconds > 0) 'away ${awayText(a.awaySeconds)}',
                if (a.scanFlags > 0) '${a.scanFlags} unclear mark${a.scanFlags == 1 ? '' : 's'}',
                if (a.corrected > 0) '${a.corrected} confirmed by hand',
              ].join(' · ')),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${fmtMarks(a.score)} · ${pct(a.score)}', style: t.titleSmall),
                if (a.sheetPath != null)
                  IconButton(
                    tooltip: 'See the OMR sheet',
                    icon: const Icon(Icons.image_outlined),
                    onPressed: () => showSheetPhoto(context, a),
                  ),
                if (test.isOmr) _RescanButton(test: test, attempt: a),
              ]),
            ),
        ]),
        const SizedBox(height: Space.sm),
        Text('"Left the app" counts how often the cadet switched away during the test.',
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
      ],
    ]);
  }
}

class _AccuracyRow extends StatelessWidget {
  const _AccuracyRow({required this.label, required this.accuracy});

  final String label;
  final double accuracy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = accuracy < 0.4
        ? Theme.of(context).colorScheme.error
        : accuracy < 0.6
            ? context.status.warning
            : context.status.success;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(children: [
        Expanded(flex: 3, child: Text(label, style: t.bodyMedium, overflow: TextOverflow.ellipsis)),
        Expanded(
          flex: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: accuracy, minHeight: 8, color: color),
          ),
        ),
        SizedBox(width: 48, child: Text('${(accuracy * 100).round()}%', textAlign: TextAlign.end, style: t.labelMedium)),
      ]),
    );
  }
}

/// Print the sheets, start the exam, and see where it is.
class _OmrControls extends ConsumerStatefulWidget {
  const _OmrControls({required this.test, required this.now});

  final TestDefinition test;
  final DateTime now;

  @override
  ConsumerState<_OmrControls> createState() => _OmrControlsState();
}

class _OmrControlsState extends ConsumerState<_OmrControls> {
  bool _busy = false;

  Future<void> _print() async {
    final t = widget.test;
    final pattern = ExamPattern.byId(t.pattern ?? 'bcert');
    try {
      final bytes = await buildOmrSheetPdf(pattern: pattern, sheetCode: t.sheetCode ?? 0, testTitle: t.title);
      await Printing.sharePdf(bytes: bytes, filename: 'OMR ${t.title}.pdf');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text("Couldn't make the OMR sheet: $e")));
    }
  }

  Future<void> _start() async {
    final t = widget.test;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start the exam now?'),
        content: Text('Cadets see the questions on their phones straight away. The paper runs for '
            '${t.durationMinutes ~/ 60} h${t.durationMinutes % 60 == 0 ? '' : ' ${t.durationMinutes % 60} min'}, '
            'then they have ${t.uploadMinutes} minutes to scan their sheets.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start exam')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(testsProvider.notifier).start(t);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.test;
    final tt = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final started = t.startedAt != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.description_outlined, color: c.primary),
            const SizedBox(width: Space.sm),
            Expanded(child: Text('OMR mock · sheet ${formatSheetCode(t.sheetCode ?? 0)}', style: tt.titleMedium)),
          ]),
          const SizedBox(height: Space.xs),
          Text(
            !started
                ? 'Not started. Print one sheet per cadet (A4, actual size), hand them out, then start the exam.'
                : testStatus(t, widget.now),
            style: tt.bodyMedium?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: Space.md),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            OutlinedButton.icon(onPressed: _print, icon: const Icon(Icons.print_outlined), label: const Text('Print OMR sheet')),
            if (!started)
              FilledButton.icon(
                onPressed: _busy ? null : _start,
                icon: const Icon(Icons.play_arrow),
                label: Text(_busy ? 'Starting…' : 'Start exam'),
              ),
            if (started) ...[
              if (widget.now.isBefore(t.paperEndsAt!.add(const Duration(minutes: 30))))
                OutlinedButton.icon(
                  onPressed: () => giveExtraTime(context, ref, t, paper: true),
                  icon: const Icon(Icons.more_time),
                  label: const Text('Extra paper time'),
                ),
              OutlinedButton.icon(
                onPressed: () => giveExtraTime(context, ref, t, paper: false),
                icon: const Icon(Icons.upload_file),
                label: const Text('Extra upload time'),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// The photographed sheet, to check a cadet's marks by eye.
Future<void> showSheetPhoto(BuildContext context, AttemptRecord a) async {
  final container = ProviderScope.containerOf(context);
  final url = await container.read(unitRepositoryProvider)?.sheetUrl(a.sheetPath!);
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => Scaffold(
      appBar: AppBar(title: Text('${a.cadetName} · Set ${a.setLabel ?? '–'}')),
      body: url == null
          ? const EmptyState(icon: Icons.image_not_supported_outlined, title: "Couldn't open the photo", message: 'Try again in a moment.')
          : InteractiveViewer(maxScale: 6, child: Center(child: Image.network(url))),
    ),
  ));
}

/// "45 s", "2 min 10 s".
String awayText(int seconds) {
  if (seconds < 60) return '$seconds s';
  final m = seconds ~/ 60, r = seconds % 60;
  return r == 0 ? '$m min' : '$m min $r s';
}

/// Senior / ANO: the sheet was read wrong, so let the cadet scan it again.
class _RescanButton extends ConsumerWidget {
  const _RescanButton({required this.test, required this.attempt});

  final TestDefinition test;
  final AttemptRecord attempt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(unitRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Allow re-scan',
      icon: const Icon(Icons.restart_alt),
      onPressed: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Let ${attempt.cadetName} scan again?'),
            content: const Text('Use this when the sheet photo was read wrong. Their current score is removed and they '
                'get 30 minutes to scan the same sheet again from the app, even if uploads have closed.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Allow re-scan')),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        try {
          final until = await repo.allowRescan(test.id, attempt.cadetId);
          ref.invalidate(testReportProvider(test.id));
          messenger.showSnackBar(SnackBar(
              content: Text('${attempt.cadetName} can scan again until ${DateFormat('h:mm a').format(until.toLocal())}. '
                  'Tell them to open the mock from the app.')));
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e is UnitDataFailure ? e.message : "Couldn't allow the re-scan.")));
        }
      },
    );
  }
}

/// Senior / ANO: more time for everyone. [paper]: more paper time for an
/// OMR mock (its upload window moves too); otherwise more upload time, or a
/// later deadline for a test in the app.
Future<void> giveExtraTime(BuildContext context, WidgetRef ref, TestDefinition t, {required bool paper}) async {
  final repo = ref.read(unitRepositoryProvider);
  if (repo == null) return;
  final what = paper ? 'paper time' : (t.isOmr ? 'upload time' : 'time before the deadline');
  final minutes = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Extra $what for everyone'),
      children: [
        for (final m in paper || t.isOmr ? const [5, 10, 15, 30] : const [15, 30, 60, 120])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text('+ $m minutes')),
      ],
    ),
  );
  if (minutes == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final closes = await repo.extendTest(t.id, paperMinutes: paper ? minutes : 0, uploadMinutes: paper ? 0 : minutes);
    await ref.read(testsProvider.notifier).reload();
    final time = DateFormat('h:mm a');
    final updated = ref.read(testsProvider).where((x) => x.id == t.id).firstOrNull ?? t;
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(paper
          ? 'Paper now ends at ${time.format(updated.paperEndsAt!.toLocal())}. Cadets in Airplane mode get it when their '
              'timer ends: tell them to turn internet on and tap "Check for extra time", then go offline again.'
          : 'Uploads now close at ${closes == null ? '-' : time.format(closes.toLocal())}. Cadets get it as soon as they are online.'),
    ));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e is UnitDataFailure ? e.message : "Couldn't give extra time.")));
  }
}
