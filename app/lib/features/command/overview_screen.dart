import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/user.dart';
import '../../data/models/queries.dart';
import '../../data/providers.dart';
import '../shared/report_screens.dart';
import '../shared/update_banner.dart';
import '../shared/widgets.dart';
import 'parade_state_screen.dart';
import 'training_screens.dart';
import 'nominal_roll_screen.dart';
import '../../data/models/comms.dart';

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final live = ref.watch(isLiveProvider);
    final upcoming = ref.watch(upcomingEventsProvider).take(4).toList();

    return PageBody(children: [
      const _CommandHeader(),
      const UpdateBanner(),
      if (!live) ...[
        const SizedBox(height: Space.sm),
        const Align(alignment: Alignment.centerLeft, child: DemoBadge(text: 'Sample unit')),
      ],
      const _QuickActions(),
      if (user?.role.isAno ?? false) const _CommandTeamCard(),
      const SectionHeader('Unit at a glance'),
      if (live) const _LiveSummary() else const _SampleSummary(),
      SectionHeader('Coming up', action: 'Calendar', onAction: () => context.go(Routes.commandCalendar)),
      if (upcoming.isEmpty)
        const EmptyState(icon: Icons.event_available, title: 'Nothing scheduled',
            message: 'Add parades, camps and exams from the Calendar.')
      else
        ListCard(children: [for (final e in upcoming) EventTile(e)]),
    ]);
  }
}

/// Who is on duty, with the NCC colours.
class _CommandHeader extends ConsumerWidget {
  const _CommandHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final now = ref.watch(clockProvider)();
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final hour = now.hour;
    final greet = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        gradient: LinearGradient(colors: [c.primary, Color.lerp(c.primary, c.secondary, 0.45)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(DateFormat('EEEE, d MMMM').format(now).toUpperCase(),
                style: t.labelMedium?.copyWith(color: c.onPrimary.withValues(alpha: 0.8), letterSpacing: 1.1)),
          ),
          if (user != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
              decoration: BoxDecoration(color: c.onPrimary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(Radii.sm)),
              child: Text(user.position, style: t.labelMedium?.copyWith(color: c.onPrimary, fontWeight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: Space.xs),
        Text('$greet, ${user?.firstName ?? ''}', style: t.headlineSmall?.copyWith(color: c.onPrimary)),
        if (user?.unitName != null)
          Text(user!.unitName!, style: t.bodySmall?.copyWith(color: c.onPrimary.withValues(alpha: 0.85))),
      ]),
    );
  }
}

/// The jobs seniors do every week, one tap each, grouped so nothing is hidden.
class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  Future<void> _paradeState(BuildContext context, WidgetRef ref) async {
    final now = ref.read(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    bool nearToday(CalendarEvent e) =>
        e.kind == EventKind.parade && !e.startsAt.isBefore(today.subtract(const Duration(days: 1))) && e.startsAt.isBefore(today.add(const Duration(days: 2)));
    var parades = ref.read(eventsProvider).where(nearToday).toList()
      ..sort((a, b) => a.startsAt.difference(now).abs().compareTo(b.startsAt.difference(now).abs()));
    var event = parades.firstOrNull;
    if (event == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Start today's parade state?"),
          content: const Text('There is no parade on the calendar today. Phoenix will add "Parade" for today (0700-1200) and open attendance.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start')),
          ],
        ),
      );
      if (ok != true) return;
      final starts = DateTime(today.year, today.month, today.day, 7);
      try {
        await ref.read(eventsProvider.notifier).add(CalendarEvent(
              id: 'e${DateTime.now().microsecondsSinceEpoch}',
              title: 'Parade',
              kind: EventKind.parade,
              startsAt: starts,
              endsAt: DateTime(today.year, today.month, today.day, 12),
            ));
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        return;
      }
      parades = ref.read(eventsProvider).where((e) => e.kind == EventKind.parade && e.startsAt == starts).toList();
      event = parades.firstOrNull;
      if (event == null) return;
    }
    if (!context.mounted) return;
    final e = event;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ParadeStateScreen(event: e)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final live = ref.watch(isLiveProvider);
    final c = Theme.of(context).colorScheme;
    final command = user?.isCommand ?? false;
    final handlesQueries = live && (user?.canHandleQueries(toAllSeniors: true) ?? false);
    final waiting = handlesQueries ? (ref.watch(queryInboxProvider).value ?? const <AnonQuery>[]).where((q) => q.awaitingSenior).length : 0;
    final now = ref.watch(clockProvider)();
    final rollCalls = ref.watch(upcomingEventsProvider).where((e) => e.needsResponse && e.repliesOpen(now)).length;
    final drafts = ref.watch(testsProvider).where((t) => t.isDraft).length;
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

    Widget group(String title, List<Widget> tiles) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader(title),
          TileGrid(minTileWidth: 165, children: tiles),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      group('Today', [
        ActionTile(
          icon: Icons.fact_check_outlined,
          label: 'Parade state',
          caption: 'Take attendance, send to ANO',
          color: c.primary,
          onTap: () => _paradeState(context, ref),
        ),
        ActionTile(
          icon: Icons.fitness_center,
          label: 'Training session',
          caption: 'Strength, IDSSC, RDC, TSC… by year',
          color: c.primary,
          onTap: () => startTrainingSession(context, ref),
        ),
        ActionTile(
          icon: Icons.how_to_reg_outlined,
          label: 'Roll-calls',
          caption: rollCalls == 0 ? 'Ask cadets to confirm an event' : '$rollCalls open for replies',
          color: c.primary,
          onTap: () => context.go(Routes.commandCalendar),
        ),
      ]),
      group('Paperwork', [
        ActionTile(
          icon: Icons.summarize_outlined,
          label: 'Event report',
          caption: 'Answers + photos → Word report',
          color: const Color(0xFF2E7D32),
          onTap: () => push(const ReportsScreen()),
        ),
        if (command) ...[
          ActionTile(
            icon: Icons.table_view_outlined,
            label: 'Nominal roll',
            caption: "In the unit's Excel format",
            color: const Color(0xFF2E7D32),
            onTap: () => push(const NominalRollScreen()),
          ),
          ActionTile(
            icon: Icons.description_outlined,
            label: 'Camp documents',
            caption: 'Fill the AJI / camp form',
            color: const Color(0xFF2E7D32),
            onTap: () => push(const NominalRollScreen(forCampDocs: true)),
          ),
        ],
      ]),
      group('Training', [
        ActionTile(
          icon: Icons.assignment_outlined,
          label: 'Mock exams',
          caption: drafts > 0 ? '$drafts draft${drafts == 1 ? '' : 's'} to check' : 'B / C Cert pattern, OMR',
          color: c.tertiary,
          badge: drafts,
          onTap: () => context.go(Routes.tests),
        ),
        ActionTile(
          icon: Icons.rule_outlined,
          label: 'Check answers',
          caption: 'Confirm AI-set précis answers',
          color: c.tertiary,
          onTap: () => context.push(Routes.review),
        ),
        ActionTile(
          icon: Icons.insights_outlined,
          label: 'Performance',
          caption: 'Who is at risk, weak subjects',
          color: c.tertiary,
          onTap: () => context.push(Routes.unitPerformance),
        ),
        ActionTile(
          icon: Icons.library_books_outlined,
          label: 'Knowledge base',
          caption: 'Précis books loaded',
          color: c.tertiary,
          onTap: () => context.go(Routes.knowledge),
        ),
      ]),
      group('Cadets', [
        ActionTile(
          icon: Icons.monitor_heart_outlined,
          label: 'Attendance monitor',
          caption: "Who isn't regular, % per cadet",
          color: c.secondary,
          onTap: () => push(const AttendanceMonitorScreen()),
        ),
        ActionTile(
          icon: Icons.timeline,
          label: 'Event timeline',
          caption: 'Every parade, session and camp',
          color: c.secondary,
          onTap: () => push(const TimelineScreen()),
        ),
        if (handlesQueries)
          ActionTile(
            icon: Icons.forum_outlined,
            label: 'Anonymous queries',
            caption: waiting == 0 ? 'Nothing waiting' : '$waiting waiting for a reply',
            color: c.secondary,
            badge: waiting,
            onTap: () => context.push(Routes.queryInbox),
          ),
        ActionTile(
          icon: Icons.campaign_outlined,
          label: 'Post a notice',
          caption: 'Announcement to the unit',
          color: c.secondary,
          onTap: () => context.go(Routes.commandAnnouncements),
        ),
      ]),
    ]);
  }
}

/// Live unit: who has joined, how tests are going, who needs help.
class _LiveSummary extends ConsumerWidget {
  const _LiveSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider);
    final tests = ref.watch(testsProvider);
    final averages = ref.watch(testAveragesProvider);
    final bank = ref.watch(questionBankProvider);
    final now = ref.watch(clockProvider)();
    final cadets = members.where((m) => !m.role.isAno).toList();
    final seniors = members.where((m) => m.role == AppRole.seniorCadet).length;
    final open = tests.where((t) => t.isOpen(now)).length;
    final avg = averages.isEmpty ? null : averages.values.reduce((a, b) => a + b) / averages.length;
    final byId = {for (final m in members) m.id: m};
    final struggling = [
      for (final e in averages.entries)
        if (e.value < 50 && byId[e.key] != null) (byId[e.key]!, e.value),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TileGrid(minTileWidth: 170, children: [
        StatTile(label: 'Cadets joined', value: '${cadets.length}', icon: Icons.groups_outlined),
        StatTile(label: 'Senior cadets', value: '$seniors', icon: Icons.military_tech_outlined),
        StatTile(label: 'Tests open', value: '$open / ${tests.length}', icon: Icons.assignment_outlined),
        StatTile(label: 'Avg test score', value: avg == null ? '—' : '${avg.round()}%', icon: Icons.quiz_outlined),
      ]),
      const SectionHeader('Needs attention'),
      if (bank.isEmpty)
        Card(
          child: ListTile(
            leading: Icon(Icons.fact_check_outlined, color: context.status.warning),
            title: const Text('No practice questions yet'),
            subtitle: const Text('They appear once the précis questions are loaded for your unit (setup files 24-38 and 45).'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.review),
          ),
        )
      else if (struggling.isEmpty)
        EmptyState(
          icon: Icons.check_circle_outline,
          title: tests.isEmpty ? 'Host your first test' : 'No one is below 50%',
          message: tests.isEmpty
              ? 'Create a test from the Tests tab; cadets averaging under 50% will show up here.'
              : 'Cadets averaging under 50% across your tests will show up here.',
        )
      else
        ListCard(children: [
          for (final (m, pct) in struggling.take(8))
            ListTile(
              leading: Icon(Icons.trending_down, color: context.status.warning),
              title: Text(m.displayName),
              subtitle: const Text('Averaging under 50% in unit tests'),
              trailing: Text('${pct.round()}%'),
            ),
        ]),
    ]);
  }
}

/// Sample unit with attendance-based eligibility, to show what a full unit looks like.
class _SampleSummary extends ConsumerWidget {
  const _SampleSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = ref.watch(rosterProvider);
    final eligible = roster.where((r) => r.eligibility.isEligible).length;
    final avgAttendance = roster.isEmpty
        ? 0
        : roster.map((r) => r.attendance).reduce((a, b) => a + b) / roster.length * 100;
    final mocks = [for (final r in roster) if (r.mockAverage != null) r.mockAverage!];
    final avgMock = mocks.isEmpty ? null : mocks.reduce((a, b) => a + b) / mocks.length;
    final atRisk = roster.where((r) => !r.eligibility.isEligible).toList()
      ..sort((a, b) => b.eligibility.periodsNeeded.compareTo(a.eligibility.periodsNeeded));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TileGrid(minTileWidth: 170, children: [
        StatTile(label: 'Cadets', value: '${roster.length}', icon: Icons.groups_outlined),
        StatTile(label: 'Avg attendance', value: '${avgAttendance.round()}%', icon: Icons.how_to_reg_outlined),
        StatTile(label: 'Exam eligible', value: '$eligible / ${roster.length}', icon: Icons.verified_outlined),
        StatTile(label: 'Avg mock score', value: avgMock == null ? '—' : '${avgMock.round()}%', icon: Icons.quiz_outlined),
      ]),
      const SectionHeader('Needs attention'),
      if (atRisk.isEmpty)
        const EmptyState(icon: Icons.check_circle_outline, title: 'Everyone is on track',
            message: 'All cadets currently meet their certificate requirements.')
      else
        ListCard(children: [
          for (final r in atRisk)
            ListTile(
              leading: Icon(Icons.warning_amber_rounded, color: context.status.warning),
              title: Text(r.user.displayName),
              subtitle: Text(r.eligibility.blockers.join(' · ')),
              trailing: Text('${(r.attendance * 100).round()}%'),
            ),
        ]),
    ]);
  }
}


/// For the ANO, who supervises: who runs the unit day to day.
class _CommandTeamCard extends ConsumerWidget {
  const _CommandTeamCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final team = [for (final m in ref.watch(membersProvider)) if (m.appointment != null) m]
      ..sort((a, b) => a.appointment!.index.compareTo(b.appointment!.index));
    final command = team.where((m) => m.appointment!.isCommand).toList();
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.military_tech_outlined, color: c.primary),
              const SizedBox(width: Space.sm),
              Expanded(child: Text('Unit command', style: t.titleMedium)),
              TextButton(onPressed: () => context.go(Routes.cadets), child: const Text('Appointments')),
            ]),
            const SizedBox(height: Space.xs),
            if (command.isEmpty)
              Text('No CSUO or SUO appointed yet. Appoint them from Cadets: they run the unit day to day '
                  '(roster, mocks, roll-calls, anonymous queries) while you supervise.',
                  style: t.bodyMedium?.copyWith(color: context.status.warning))
            else ...[
              Text('They run the unit day to day; you supervise and can step in on anything.', style: t.bodySmall),
              const SizedBox(height: Space.sm),
              Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                for (final m in team)
                  Chip(
                    avatar: CircleAvatar(
                      backgroundColor: m.appointment!.isCommand ? c.primary : c.surfaceContainerHighest,
                      child: Text(m.appointment!.label[0],
                          style: t.labelSmall?.copyWith(color: m.appointment!.isCommand ? c.onPrimary : c.onSurfaceVariant)),
                    ),
                    label: Text('${m.appointment!.label} · ${m.fullName}'),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
