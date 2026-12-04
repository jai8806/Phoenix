import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files/save_file.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/cadet_record.dart';
import '../../data/models/comms.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/parade_state.dart';
import '../../domain/training.dart';
import '../../domain/xlsx.dart';
import '../shared/widgets.dart';
import 'parade_state_screen.dart';

const _yearShort = {1: '1st', 2: '2nd', 3: '3rd'};

// ---------------------------------------------------------------------------
// Start a training session
// ---------------------------------------------------------------------------

/// Pick the type and years, then take attendance like a parade state.
Future<void> startTrainingSession(BuildContext context, WidgetRef ref) async {
  final picked = await showModalBottomSheet<_NewSession>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _NewSessionSheet(now: ref.read(clockProvider)()),
  );
  if (picked == null || !context.mounted) return;
  final events = ref.read(eventsProvider.notifier);
  bool same(CalendarEvent e) =>
      e.kind == EventKind.training &&
      e.trainingType == picked.type &&
      e.startsAt == picked.startsAt &&
      e.yearsLabel == picked.event.yearsLabel;
  var event = ref.read(eventsProvider).where(same).firstOrNull;
  if (event == null) {
    try {
      await events.add(picked.event);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Couldn't start the session. ${e is UnitDataFailure ? e.message : '$e'}")));
      }
      return;
    }
    event = ref.read(eventsProvider).where(same).firstOrNull;
  }
  if (event == null || !context.mounted) return;
  final e = event;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ParadeStateScreen(event: e)));
}

class _NewSession {
  _NewSession(this.type, this.startsAt, this.event);
  final String type;
  final DateTime startsAt;
  final CalendarEvent event;
}

class _NewSessionSheet extends StatefulWidget {
  const _NewSessionSheet({required this.now});
  final DateTime now;

  @override
  State<_NewSessionSheet> createState() => _NewSessionSheetState();
}

class _NewSessionSheetState extends State<_NewSessionSheet> {
  String? _type = trainingTypes.first;
  bool _other = false;
  final _otherName = TextEditingController();
  final _place = TextEditingController();
  final Set<int> _years = {1, 2, 3};
  late DateTime _day = DateTime(widget.now.year, widget.now.month, widget.now.day);
  late TimeOfDay _start = TimeOfDay(hour: widget.now.hour, minute: 0);

  @override
  void dispose() {
    _otherName.dispose();
    _place.dispose();
    super.dispose();
  }

  String? get _name => _other ? (_otherName.text.trim().isEmpty ? null : _otherName.text.trim()) : _type;

  void _done() {
    final name = _name;
    if (name == null || _years.isEmpty) return;
    final starts = DateTime(_day.year, _day.month, _day.day, _start.hour, _start.minute);
    final years = _years.length == 3 ? null : (_years.toList()..sort());
    final event = CalendarEvent(
      id: 't${DateTime.now().microsecondsSinceEpoch}',
      title: name,
      kind: EventKind.training,
      startsAt: starts,
      endsAt: starts.add(const Duration(hours: 2)),
      location: _place.text.trim().isEmpty ? null : _place.text.trim(),
      trainingType: name,
      forYears: years,
    );
    Navigator.pop(context, _NewSession(name, starts, event));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final all = _years.length == 3;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, MediaQuery.viewInsetsOf(context).bottom + Space.lg),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Training session', style: t.titleLarge),
          const SizedBox(height: Space.xs),
          Text('Pick the training and who it is for, then mark attendance.',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: Space.md),
          Text('Training', style: t.labelLarge),
          const SizedBox(height: Space.xs),
          Wrap(spacing: Space.sm, runSpacing: Space.xs, children: [
            for (final type in trainingTypes)
              ChoiceChip(
                label: Text(type),
                selected: !_other && _type == type,
                onSelected: (_) => setState(() {
                  _other = false;
                  _type = type;
                }),
              ),
            ChoiceChip(label: const Text('Other'), selected: _other, onSelected: (_) => setState(() => _other = true)),
          ]),
          if (_other) ...[
            const SizedBox(height: Space.sm),
            TextField(
              controller: _otherName,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Training name', hintText: 'e.g. Guard of honour practice'),
            ),
          ],
          const SizedBox(height: Space.md),
          Text('For', style: t.labelLarge),
          const SizedBox(height: Space.xs),
          Wrap(spacing: Space.sm, runSpacing: Space.xs, children: [
            ChoiceChip(label: const Text('All years'), selected: all, onSelected: (_) => setState(() => _years.addAll({1, 2, 3}))),
            for (final y in [1, 2, 3])
              FilterChip(
                label: Text('${_yearShort[y]} years'),
                selected: !all && _years.contains(y),
                onSelected: (v) => setState(() {
                  if (all) _years.clear();
                  v ? _years.add(y) : _years.remove(y);
                }),
              ),
          ]),
          if (_years.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text('Pick at least one year.', style: t.bodySmall?.copyWith(color: c.error)),
            ),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(widget.now.year - 1),
                    lastDate: DateTime(widget.now.year + 1, 12, 31),
                  );
                  if (d != null) setState(() => _day = d);
                },
                icon: const Icon(Icons.event),
                label: Text(DateFormat('EEE d MMM').format(_day)),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final tm = await showTimePicker(context: context, initialTime: _start);
                  if (tm != null) setState(() => _start = tm);
                },
                icon: const Icon(Icons.schedule),
                label: Text(_start.format(context)),
              ),
            ),
          ]),
          const SizedBox(height: Space.sm),
          TextField(controller: _place, decoration: const InputDecoration(labelText: 'Place (optional)', isDense: true)),
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _name == null || _years.isEmpty ? null : _done,
              icon: const Icon(Icons.how_to_reg),
              label: const Text('Take attendance'),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared filters
// ---------------------------------------------------------------------------

enum _Period {
  month('Last 30 days'),
  term('This training year'),
  all('All time');

  const _Period(this.label);
  final String label;

  DateTime? from(DateTime now) => switch (this) {
        _Period.month => now.subtract(const Duration(days: 30)),
        _Period.term => DateTime(now.month >= 7 ? now.year : now.year - 1, 7),
        _Period.all => null,
      };
}

/// Sessions that take attendance: parades, training sessions and events.
bool _attendanceKind(CalendarEvent e) =>
    e.kind == EventKind.parade || e.kind == EventKind.training || e.kind == EventKind.event || e.kind == EventKind.camp;

// ---------------------------------------------------------------------------
// Timeline
// ---------------------------------------------------------------------------

/// Every parade, training session, camp and event, newest first, with turnout.
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  String? _type; // a session label, or null for all
  int? _year;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final now = ref.watch(clockProvider)();
    final events = ref.watch(eventsProvider);
    final marks = ref.watch(allAttendanceProvider);
    final cadets = ref.watch(unitCadetListProvider);
    // 2nd / 3rd year trainers fix attendance only at training sessions.
    final admin = ref.watch(authControllerProvider)?.role.canAdminister ?? false;
    final labels = {for (final e in events) sessionLabel(e)}.toList()..sort();
    final shown = [
      for (final e in events)
        if ((_type == null || sessionLabel(e) == _type) && (_year == null || e.isForYear(_year!))) e,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    final upcoming = shown.where((e) => e.startsAt.isAfter(now)).toList().reversed.toList();
    final past = shown.where((e) => !e.startsAt.isAfter(now)).toList();
    final byMonth = <String, List<CalendarEvent>>{};
    for (final e in past) {
      byMonth.putIfAbsent(DateFormat('MMMM yyyy').format(e.startsAt), () => []).add(e);
    }

    Widget tile(CalendarEvent e) {
      final m = marks.value?[e.id];
      final turn = cadets.value == null ? null : turnout(e, cadets.value!, m);
      final past = !e.startsAt.isAfter(now);
      final status = turn != null && turn.taken
          ? '${turn.present}/${turn.strength - turn.excused} present · ${turn.percent}%'
          : (past && _attendanceKind(e) ? 'Attendance not taken' : null);
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: c.secondaryContainer,
          child: Icon(eventIcon(e.kind), color: c.onSecondaryContainer, size: 20),
        ),
        title: Text(e.title),
        subtitle: Text([
          DateFormat('EEE d MMM · HH:mm').format(e.startsAt),
          if (e.kind == EventKind.training || !e.forAllYears) e.yearsLabel,
          ?status,
        ].join(' · ')),
        trailing: turn != null && turn.taken
            ? _PercentBadge(turn.percent)
            : (past && _attendanceKind(e) ? const Icon(Icons.chevron_right) : null),
        onTap: _attendanceKind(e) && (admin || e.kind == EventKind.training)
            ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ParadeStateScreen(event: e)))
                .then((_) => ref.invalidate(allAttendanceProvider))
            : null,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Event timeline')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(allAttendanceProvider);
          await ref.read(eventsProvider.notifier).reload();
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xl), children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ChoiceChip(label: const Text('Everything'), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
              for (final l in labels) ...[
                const SizedBox(width: Space.xs),
                ChoiceChip(label: Text(l), selected: _type == l, onSelected: (_) => setState(() => _type = l)),
              ],
            ]),
          ),
          const SizedBox(height: Space.xs),
          Wrap(spacing: Space.xs, children: [
            ChoiceChip(label: const Text('All years'), selected: _year == null, onSelected: (_) => setState(() => _year = null)),
            for (final y in [1, 2, 3])
              ChoiceChip(label: Text('${_yearShort[y]} years'), selected: _year == y, onSelected: (_) => setState(() => _year = y)),
          ]),
          if (marks.hasError)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text("Couldn't load attendance: ${marks.error}", style: t.bodySmall?.copyWith(color: c.error)),
            ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: Space.xl),
              child: EmptyState(icon: Icons.timeline, title: 'Nothing here yet',
                  message: 'Parades, training sessions, camps and events show here as they are added.'),
            ),
          if (upcoming.isNotEmpty) ...[
            const SectionHeader('Coming up'),
            ListCard(children: [for (final e in upcoming) tile(e)]),
          ],
          for (final entry in byMonth.entries) ...[
            SectionHeader('${entry.key} · ${entry.value.length}'),
            ListCard(children: [for (final e in entry.value) tile(e)]),
          ],
        ]),
      ),
    );
  }
}

class _PercentBadge extends StatelessWidget {
  const _PercentBadge(this.percent);
  final int percent;

  @override
  Widget build(BuildContext context) {
    final color = percent >= 75
        ? context.status.success
        : percent >= 50
            ? context.status.warning
            : Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
      child: Text('$percent%', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
    );
  }
}

// ---------------------------------------------------------------------------
// Attendance monitor
// ---------------------------------------------------------------------------

/// Who is regular and who isn't, sessions per type, and every cadet's record.
class AttendanceMonitorScreen extends ConsumerStatefulWidget {
  const AttendanceMonitorScreen({super.key});

  @override
  ConsumerState<AttendanceMonitorScreen> createState() => _AttendanceMonitorScreenState();
}

class _AttendanceMonitorScreenState extends ConsumerState<AttendanceMonitorScreen> {
  _Period _period = _Period.term;
  int? _year;
  String? _wing;
  String? _type;
  String _query = '';

  ({List<CadetAttendance> rows, List<SessionTurnout> sessions, List<CalendarEvent> events}) _compute(
      List<CalendarEvent> all, List<CadetRecord> cadets, Map<String, Map<String, Mark>> marks, DateTime now) {
    final from = _period.from(now);
    final events = [
      for (final e in all)
        if (_attendanceKind(e) &&
            !e.startsAt.isAfter(now) &&
            (from == null || !e.startsAt.isBefore(from)) &&
            (_type == null || sessionLabel(e) == _type) &&
            (marks[e.id] ?? const {}).isNotEmpty)
          e,
    ];
    final who = [
      for (final c in cadets)
        if ((_wing == null || c.wing == _wing) && (_year == null || c.nccYear(now).clamp(1, 3) == _year)) c,
    ];
    return (
      rows: attendanceByCadet(cadets: who, events: events, marks: marks),
      sessions: [for (final e in events) turnout(e, who, marks[e.id])],
      events: events,
    );
  }

  Future<void> _export(List<CadetAttendance> rows, DateTime now) async {
    final sorted = [...rows]..sort((a, b) => a.rate.compareTo(b.rate));
    final bytes = buildRollXlsx(
      title: 'Attendance · ${_period.label}${_type == null ? '' : ' · $_type'} · ${DateFormat('dd/MM/yyyy').format(now)}',
      headers: ['Sl No', 'Regt No', 'Rank', 'Name', 'Year', 'Wing', 'Sessions', 'Present', 'Excused', 'Absent', 'Attendance %', 'Missed in a row', 'Regular?'],
      widths: [6, 22, 8, 28, 6, 6, 9, 8, 8, 8, 12, 12, 10],
      sheetName: 'Attendance',
      rows: [
        for (final (i, a) in sorted.indexed)
          [
            '${i + 1}', a.cadet.regtNo, a.cadet.rank, a.cadet.name, '${a.cadet.nccYear(now).clamp(1, 3)}', a.cadet.wing,
            '${a.expected}', '${a.present}', '${a.excused}', '${a.absent}', '${a.percent}', '${a.missedInARow}',
            isIrregular(a) ? 'NOT REGULAR' : 'Yes',
          ],
      ],
    );
    try {
      await saveOrShareFile(bytes,
          fileName: 'Attendance ${DateFormat('yyyy-MM-dd').format(now)}.xlsx',
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          subject: 'Attendance report');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't make the file: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final now = ref.watch(clockProvider)();
    final all = ref.watch(eventsProvider);
    final marksAsync = ref.watch(allAttendanceProvider);
    final cadetsAsync = ref.watch(unitCadetListProvider);

    Widget body;
    if (marksAsync.hasError || cadetsAsync.hasError) {
      body = EmptyState(
        icon: Icons.cloud_off,
        title: "Couldn't load attendance",
        message: '${marksAsync.error ?? cadetsAsync.error}',
        action: FilledButton(
          onPressed: () => ref
            ..invalidate(allAttendanceProvider)
            ..invalidate(unitCadetListProvider),
          child: const Text('Try again'),
        ),
      );
    } else if (!marksAsync.hasValue || !cadetsAsync.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final marks = marksAsync.value!;
      final cadets = cadetsAsync.value!;
      final r = _compute(all, cadets, marks, now);
      final irregular = r.rows.where(isIrregular).toList()..sort((a, b) => a.rate.compareTo(b.rate));
      final types = summaryByType(r.sessions);
      final taken = r.sessions.where((s) => s.taken).toList();
      final avg = taken.isEmpty ? 0 : (taken.map((s) => s.percent).reduce((a, b) => a + b) / taken.length).round();
      final labels = {for (final e in all) if (_attendanceKind(e) && (marks[e.id] ?? const {}).isNotEmpty) sessionLabel(e)}.toList()..sort();
      final q = _query.trim().toUpperCase();
      final list = [
        for (final a in r.rows)
          if (q.isEmpty || a.cadet.name.toUpperCase().contains(q) || a.cadet.regtNo.toUpperCase().contains(q)) a,
      ]..sort((a, b) => a.rate.compareTo(b.rate));

      body = ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xl), children: [
        Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
          for (final p in _Period.values)
            ChoiceChip(label: Text(p.label), selected: _period == p, onSelected: (_) => setState(() => _period = p)),
        ]),
        const SizedBox(height: Space.xs),
        Wrap(spacing: Space.xs, runSpacing: Space.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ChoiceChip(label: const Text('All years'), selected: _year == null, onSelected: (_) => setState(() => _year = null)),
          for (final y in [1, 2, 3])
            ChoiceChip(label: Text('${_yearShort[y]} yr'), selected: _year == y, onSelected: (_) => setState(() => _year = y)),
          const SizedBox(width: Space.sm),
          for (final w in [null, 'SD', 'SW'])
            ChoiceChip(label: Text(w ?? 'SD + SW'), selected: _wing == w, onSelected: (_) => setState(() => _wing = w)),
        ]),
        const SizedBox(height: Space.xs),
        DropdownButtonFormField<String?>(
          initialValue: labels.contains(_type) ? _type : null,
          isDense: true,
          decoration: const InputDecoration(labelText: 'Session type', isDense: true),
          items: [
            const DropdownMenuItem(value: null, child: Text('All sessions')),
            for (final l in labels) DropdownMenuItem(value: l, child: Text(l)),
          ],
          onChanged: (v) => setState(() => _type = v),
        ),
        const SizedBox(height: Space.md),
        Row(children: [
          Expanded(child: _Stat(label: 'Sessions held', value: '${taken.length}')),
          const SizedBox(width: Space.sm),
          Expanded(child: _Stat(label: 'Average turnout', value: taken.isEmpty ? '–' : '$avg%')),
          const SizedBox(width: Space.sm),
          Expanded(child: _Stat(label: 'Not regular', value: '${irregular.length}', alert: irregular.isNotEmpty)),
        ]),
        if (taken.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: Space.xl),
            child: EmptyState(
              icon: Icons.fact_check_outlined,
              title: 'No attendance taken in this period',
              message: 'Take a parade state or start a training session, and attendance shows here.',
            ),
          )
        else ...[
          SectionHeader('Not regular (${irregular.length})'),
          Text('Under ${(regularThreshold * 100).round()}% of their sessions, or missed the last $missedStreakLimit in a row. '
              'Excused absences are not counted.', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: Space.xs),
          if (irregular.isEmpty)
            Text('Everyone is regular.', style: t.bodyMedium?.copyWith(color: context.status.success))
          else
            ListCard(children: [for (final a in irregular) _CadetRow(a: a, now: now, events: r.events, marks: marks)]),
          const SectionHeader('By session type'),
          ListCard(children: [
            for (final ty in types)
              ListTile(
                dense: true,
                title: Text(ty.label),
                subtitle: Text('${ty.sessions} session${ty.sessions == 1 ? '' : 's'} held'),
                trailing: _PercentBadge(ty.percent),
              ),
          ]),
          SectionHeader('All cadets (${r.rows.length})', action: 'Excel', onAction: () => _export(r.rows, now)),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Find a cadet'),
          ),
          const SizedBox(height: Space.xs),
          ListCard(children: [for (final a in list) _CadetRow(a: a, now: now, events: r.events, marks: marks)]),
        ],
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance monitor')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref
            ..invalidate(allAttendanceProvider)
            ..invalidate(unitCadetListProvider);
          await ref.read(eventsProvider.notifier).reload();
        },
        child: body,
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.alert = false});
  final String label, value;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: t.headlineSmall?.copyWith(color: alert ? c.error : null, fontWeight: FontWeight.w700)),
          Text(label, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

class _CadetRow extends StatelessWidget {
  const _CadetRow({required this.a, required this.now, required this.events, required this.marks});
  final CadetAttendance a;
  final DateTime now;
  final List<CalendarEvent> events;
  final Map<String, Map<String, Mark>> marks;

  @override
  Widget build(BuildContext context) {
    final x = a.cadet;
    final note = [
      '${_yearShort[x.nccYear(now).clamp(1, 3)]} yr ${x.wing}',
      '${a.present}/${a.counted} sessions',
      if (a.missedInARow > 0) 'missed last ${a.missedInARow}',
      if (a.excused > 0) '${a.excused} excused',
    ].join(' · ');
    return ListTile(
      dense: true,
      title: Text('${x.rank == 'CDT' ? '' : '${x.rank} '}${x.name}'),
      subtitle: Text(note),
      trailing: a.expected == 0 ? const Text('–') : _PercentBadge(a.percent),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _CadetHistory(a: a, events: events, marks: marks),
      ),
    );
  }
}

/// One cadet's sessions in the period, newest first.
class _CadetHistory extends StatelessWidget {
  const _CadetHistory({required this.a, required this.events, required this.marks});
  final CadetAttendance a;
  final List<CalendarEvent> events;
  final Map<String, Map<String, Mark>> marks;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final mine = [for (final e in events) if (expectedAt(a.cadet, e)) e]..sort((x, y) => y.startsAt.compareTo(x.startsAt));
    String word(Mark m) => switch (m) {
          Mark.present => 'Present',
          Mark.camp => 'In camp',
          Mark.excused => 'Excused',
          Mark.absent => 'Absent',
        };
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl), children: [
        Text(a.cadet.name, style: t.titleLarge),
        Text('${a.cadet.regtNo} · ${a.percent}% · ${a.present} of ${a.counted} sessions',
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        const SizedBox(height: Space.md),
        for (final e in mine)
          () {
            final m = marks[e.id]?[a.cadet.id] ?? Mark.absent;
            final bad = m == Mark.absent;
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(bad ? Icons.close : (m == Mark.excused ? Icons.remove : Icons.check),
                  color: bad ? c.error : (m == Mark.excused ? c.onSurfaceVariant : context.status.success)),
              title: Text(sessionLabel(e) == e.title ? e.title : '${sessionLabel(e)} · ${e.title}'),
              subtitle: Text(DateFormat('EEE d MMM yyyy').format(e.startsAt)),
              trailing: Text(word(m)),
            );
          }(),
      ]),
    );
  }
}
