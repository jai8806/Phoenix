import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/tokens.dart';
import '../../data/exam/exam_data.dart';
import '../../data/exam/insights.dart';
import '../../data/models/test.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../data/syllabus/syllabus.dart';
import '../../domain/practice.dart';
import '../../domain/subject_map.dart';
import '../shared/visual_notes.dart';
import '../shared/widgets.dart';
import 'practice_widgets.dart';
import 'study_screens.dart';

class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key});

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen> {
  ExamPaper _paper = ExamPaper.common;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    // Drafts never reach cadets (the server hides them); belt and braces.
    final tests = ref.watch(testsProvider).where((t) => !t.isDraft).toList();
    final track = ref.watch(certTrackProvider);
    final insights = insightsFor(track);
    final bank = ref.watch(questionBankProvider);
    final progress = ref.watch(practiceProgressProvider);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final ranked = insights.ranked(_paper);
    final done = bank.where((q) => progress.containsKey(q.id)).length;
    final topics = [
      for (final name in moreTopicNames)
        if (ref.watch(practiceStatsProvider(PracticeScope.topic(name).key)).total > 0) name,
    ];
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

    return Scaffold(
      appBar: AppBar(title: const Text('Learn')),
      body: PageBody(children: [
        SegmentedButton<CertTrack>(
          segments: [for (final tr in CertTrack.values) ButtonSegment(value: tr, label: Text(tr.label))],
          selected: {track},
          onSelectionChanged: (s) => ref.read(certTrackProvider.notifier).set(s.first),
        ),
        const SizedBox(height: Space.md),
        _ExamHero(insights: insights, track: track, done: done, total: bank.length),
        const SizedBox(height: Space.md),
        Row(children: [
          _QuickButton(icon: Icons.bolt, label: 'Quick 10', onTap: () => context.push(Routes.quiz('practice'))),
          _QuickButton(
            icon: Icons.timer_outlined,
            label: 'Full mock',
            onTap: bank.length < 40 ? null : () => context.push(Routes.quiz('mock')),
          ),
          _QuickButton(icon: Icons.event_note_outlined, label: 'Study plan', onTap: () => context.push(Routes.plan)),
          _QuickButton(icon: Icons.insights_outlined, label: 'Progress', onTap: () => context.push(Routes.progress)),
        ]),
        SectionHeader('Subjects · ${insights.marksFor(_paper)} marks'),
        SegmentedButton<ExamPaper>(
          segments: [
            for (final p in ExamPaper.values)
              ButtonSegment(value: p, label: Text(p == ExamPaper.common ? 'Common' : 'Special (Army)')),
          ],
          selected: {_paper},
          onSelectionChanged: (s) => setState(() => _paper = s.first),
        ),
        const SizedBox(height: Space.md),
        TileGrid(minTileWidth: 160, children: [for (final s in ranked) _SubjectTile(subject: s)]),
        if (topics.isNotEmpty) ...[
          SectionHeader('More from the précis'),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            for (final name in topics) _TopicChip(name: name),
          ]),
        ],
        if (tests.isNotEmpty) ...[
          const SectionHeader('Tests from your unit'),
          ListCard(children: [for (final test in tests) _TestTile(test: test, now: now)]),
        ],
        SectionHeader('Picture notes · ${visualNotes.length}'),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: visualNotes.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
            itemBuilder: (_, i) => VisualNoteThumb(visualNotes[i]),
          ),
        ),
        const SectionHeader('More'),
        ListCard(children: [
          ListTile(
            leading: Icon(Icons.auto_stories, color: c.primary),
            title: const Text('Read the précis'),
            subtitle: const Text('Army SD/SW books, chapter by chapter'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => push(const _PrecisBooksPage()),
          ),
          ListTile(
            leading: Icon(Icons.folder_shared_outlined, color: c.primary),
            title: const Text('Study library'),
            subtitle: const Text('Précis, past papers, banks and notes in Drive'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => StudyLibraryCard.open(context),
          ),
          ListTile(
            leading: Icon(Icons.list_alt, color: c.primary),
            title: const Text('Syllabus'),
            subtitle: const Text('Every subject and chapter, with periods'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => push(const _SyllabusPage()),
          ),
          ListTile(
            leading: Icon(Icons.lightbulb_outline, color: c.primary),
            title: const Text('How to revise'),
            subtitle: Text('Six habits that move your score', style: t.bodySmall),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showRevisionTips(context),
          ),
        ]),
      ]),
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final on = onTap != null;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.xs / 2),
        child: Material(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.md),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Radii.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Column(children: [
                Icon(icon, color: on ? c.primary : c.onSurfaceVariant.withValues(alpha: 0.5)),
                const SizedBox(height: Space.xs),
                Text(label, style: t.labelMedium?.copyWith(color: on ? null : c.onSurfaceVariant.withValues(alpha: 0.5))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A subject: its marks and how much of its question set is done.
class _SubjectTile extends ConsumerWidget {
  const _SubjectTile({required this.subject});
  final SubjectInsight subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final stats = ref.watch(practiceStatsProvider(PracticeScope.subject(subject.name).key));
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.subject(subject.name)),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(subjectIcon(subject.name), color: c.primary),
              const Spacer(),
              if (stats.total > 0) ProgressRing(stats: stats, size: 38, stroke: 4),
            ]),
            const SizedBox(height: Space.sm),
            SizedBox(
              height: 40,
              child: Text(subject.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(height: 1.25)),
            ),
            const SizedBox(height: 2),
            Text(
              stats.total == 0
                  ? '${subject.marks} marks'
                  : stats.complete
                      ? '${subject.marks} marks · all ${stats.total} done'
                      : '${subject.marks} marks · ${stats.done}/${stats.total} Qs',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TopicChip extends ConsumerWidget {
  const _TopicChip({required this.name});
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(practiceStatsProvider(PracticeScope.topic(name).key));
    return ActionChip(
      avatar: stats.complete ? const Icon(Icons.check_circle, size: 18) : null,
      label: Text('$name · ${stats.done}/${stats.total}'),
      onPressed: () => context.push(Routes.practice(PracticeScope.topic(name).key)),
    );
  }
}

class _PrecisBooksPage extends StatelessWidget {
  const _PrecisBooksPage();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Read the précis')),
        body: const PageBody(children: [_PrecisBooks()]),
      );
}

class _SyllabusPage extends ConsumerStatefulWidget {
  const _SyllabusPage();

  @override
  ConsumerState<_SyllabusPage> createState() => _SyllabusPageState();
}

class _SyllabusPageState extends ConsumerState<_SyllabusPage> {
  SyllabusLevel? _level;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final level = _level ?? SyllabusLevel.of(user?.division);
    final wing = user?.wing ?? Wing.army;
    return Scaffold(
      appBar: AppBar(title: Text('Syllabus · ${wing.label}')),
      body: PageBody(children: [
        SegmentedButton<SyllabusLevel>(
          segments: [for (final l in SyllabusLevel.values) ButtonSegment(value: l, label: Text(l.label))],
          selected: {level},
          onSelectionChanged: (s) => setState(() => _level = s.first),
        ),
        const SizedBox(height: Space.md),
        _SyllabusCard(syllabus: specialSyllabus(wing, level)),
        const SizedBox(height: Space.md),
        _SyllabusCard(syllabus: commonSyllabus(level)),
      ]),
    );
  }
}

class _ExamHero extends StatelessWidget {
  const _ExamHero({required this.insights, required this.track, required this.done, required this.total});

  final ExamInsights insights;
  final CertTrack track;
  final int done, total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final on = c.onPrimary;
    Widget fact(String value, String label) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: t.headlineSmall?.copyWith(color: on, height: 1)),
            const SizedBox(height: 2),
            Text(label.toUpperCase(), style: t.labelSmall?.copyWith(color: on.withValues(alpha: 0.75), letterSpacing: 1)),
          ]),
        );
    return Card(
      color: c.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${track.label.toUpperCase()} · WRITTEN EXAM',
              style: t.labelMedium?.copyWith(color: on.withValues(alpha: 0.8), letterSpacing: 1.2)),
          const SizedBox(height: Space.md),
          Row(children: [
            fact('${insights.totalMarks}', 'marks'),
            fact('${insights.questionCount}', 'questions'),
            fact('${insights.durationMinutes ~/ 60} h', 'time'),
          ]),
          const SizedBox(height: Space.sm),
          Text('Pass: ${insights.passRule} · +2 per right answer'
              '${insights.negativeMarks > 0 ? ', −${insights.negativeMarks} per wrong' : ''}',
              style: t.bodySmall?.copyWith(color: on.withValues(alpha: 0.85))),
          if (total > 0) ...[
            const SizedBox(height: Space.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.pill),
              child: LinearProgressIndicator(
                value: done / total,
                minHeight: 6,
                color: on,
                backgroundColor: on.withValues(alpha: 0.2),
              ),
            ),
            const SizedBox(height: Space.xs),
            Text('You have practised $done of $total questions', style: t.labelMedium?.copyWith(color: on)),
          ],
        ]),
      ),
    );
  }
}

class _TestTile extends StatelessWidget {
  const _TestTile({required this.test, required this.now});

  final TestDefinition test;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final m = test.marking;
    final neg = m.wrong == 0 ? 'no negative marking' : '−${_fmt(m.wrong)} per wrong';
    final d = DateFormat('EEE d MMM, h:mm a');
    final c = Theme.of(context).colorScheme;
    void go() => context.push(Routes.quiz(test.id));

    if (test.isOmr && !test.attempted) {
      final live = test.startedAt != null && !test.hasClosed(now);
      return ListTile(
        leading: Icon(Icons.description_outlined, color: live ? c.primary : null),
        title: Text(test.title),
        subtitle: Text(test.startedAt == null
            ? 'OMR mock · ${test.questionIds.length} Q · 3 h · waiting for the exam to start'
            : live
                ? (now.isBefore(test.paperEndsAt!) ? 'Live now · open the question paper' : 'Scan your OMR sheet now')
                : 'Closed · missed'),
        trailing: test.hasClosed(now) ? null : FilledButton.tonal(onPressed: () => context.push(Routes.exam(test.id)), child: Text(live ? 'Open' : 'Get ready')),
        onTap: test.hasClosed(now) ? null : () => context.push(Routes.exam(test.id)),
      );
    }
    if (test.attempted) {
      final closed = test.hasClosed(now);
      return ListTile(
        leading: const Icon(Icons.task_alt),
        title: Text(test.title),
        subtitle: Text('Scored ${_fmt(test.myScore!)} / ${_fmt(test.maxScore)} · '
            '${closed ? 'answer key open' : 'answer key after it closes'}'),
        trailing: closed ? const Icon(Icons.chevron_right) : null,
        onTap: go,
      );
    }
    if (!test.hasOpened(now)) {
      return ListTile(
        leading: const Icon(Icons.lock_clock_outlined),
        title: Text(test.title),
        subtitle: Text('Opens ${d.format(test.opensAt!)}'),
      );
    }
    if (test.hasClosed(now)) {
      return ListTile(
        leading: Icon(Icons.event_busy_outlined, color: c.onSurfaceVariant),
        title: Text(test.title),
        subtitle: const Text('Closed · missed'),
      );
    }
    return ListTile(
      leading: const Icon(Icons.assignment_outlined),
      title: Text(test.title),
      subtitle: Text([
        '${test.questionIds.length} Q · ${test.durationMinutes} min · $neg',
        if (test.closesAt != null) 'closes ${d.format(test.closesAt!)}',
        'one attempt',
      ].join(' · ')),
      trailing: FilledButton.tonal(onPressed: go, child: const Text('Start')),
    );
  }
}

String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

class _SyllabusCard extends StatelessWidget {
  const _SyllabusCard({required this.syllabus});

  final Syllabus syllabus;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
          child: Row(children: [
            Icon(syllabus.official ? Icons.verified_outlined : Icons.pending_outlined, size: 18,
                color: syllabus.official ? c.primary : c.onSurfaceVariant),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(syllabus.source, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant))),
            if (!syllabus.official) const DemoBadge(text: 'Provisional'),
          ]),
        ),
        for (final g in syllabus.groups) _GroupTile(group: g, showPeriods: syllabus.hasPeriods),
      ]),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group, required this.showPeriods});

  final SubjectGroup group;
  final bool showPeriods;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final n = group.subjects.length;
    return ExpansionTile(
      shape: const Border(),
      title: Text(group.name, style: t.titleSmall),
      subtitle: Text([
        '$n subject${n == 1 ? '' : 's'}',
        if (showPeriods) '${group.totalPeriods} periods',
      ].join(' · ')),
      children: [
        for (final s in group.subjects)
          ListTile(
            dense: true,
            leading: s.code.isEmpty
                ? const Icon(Icons.article_outlined, size: 20)
                : SizedBox(
                    width: 64,
                    child: Text(s.code, style: t.labelMedium?.copyWith(color: c.primary)),
                  ),
            title: Text(s.title),
            subtitle: showPeriods
                ? Text([
                    if (s.theoryPeriods > 0) '${s.theoryPeriods} theory',
                    if (s.practicalPeriods > 0) '${s.practicalPeriods} practical',
                    if (s.page != null) 'p. ${s.page}',
                  ].join(' · '))
                : null,
          ),
      ],
    );
  }
}

/// Opens the unit's Drive folder with every précis, past paper, question bank and note.
class StudyLibraryCard extends StatelessWidget {
  const StudyLibraryCard({super.key});

  static const _sections = [
    (Icons.menu_book_outlined, 'Précis 2025', 'Army, Tech Skills, NB & CP, Life Skills'),
    (Icons.history_edu_outlined, 'Past papers', 'B Cert 2024, 2026 (with keys) · C Cert 2024-25'),
    (Icons.quiz_outlined, 'Question banks', 'Common, Army special, OMR book'),
    (Icons.sticky_note_2_outlined, 'Notes', 'First aid, health, map reading, weapon training'),
  ];

  static Future<void> open(BuildContext context) => const StudyLibraryCard()._open(context);

  Future<void> _open(BuildContext context) async {
    final ok = await launchUrl(Uri.parse(Env.studyLibraryUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open the library. Check that a browser or Google Drive is installed.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.folder_shared_outlined, color: c.primary),
              const SizedBox(width: Space.sm),
              Expanded(child: Text('NCC B & C Cert library', style: t.titleMedium)),
              Icon(Icons.open_in_new, size: 18, color: c.onSurfaceVariant),
            ]),
            const SizedBox(height: Space.xs),
            Text('Every précis, past paper, question bank and set of notes, in Google Drive.',
                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: Space.md),
            for (final (icon, title, detail) in _sections)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: Row(children: [
                  Icon(icon, size: 18, color: c.onSurfaceVariant),
                  const SizedBox(width: Space.sm),
                  Text(title, style: t.labelLarge),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(detail, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Every précis book on the phone, to read chapter by chapter.
class _PrecisBooks extends ConsumerWidget {
  const _PrecisBooks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final precis = ref.watch(precisProvider);
    final books = precis.books;
    if (books.isEmpty) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Read the précis'),
      ListCard(children: [
        for (final b in books)
          ListTile(
            leading: Icon(b.contains('Oct 2025') ? Icons.auto_stories : Icons.menu_book_outlined, color: c.primary),
            title: Text(b),
            subtitle: Text('${precis.chaptersOf(b).length} chapters${b.contains('Oct 2025') ? ' · revised syllabus' : ''}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.book(b)),
          ),
      ]),
    ]);
  }
}
