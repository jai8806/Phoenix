import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/cadet_record.dart';
import '../../data/models/comms.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/parade_state.dart';
import '../../domain/training.dart';
import '../shared/calendar_screen.dart';
import '../shared/event_screen.dart';
import '../shared/widgets.dart';
import 'nominal_roll_screen.dart';

/// Take attendance at a parade or event (present / absent / in camp) and send
/// the parade state to the ANO on WhatsApp. Any senior cadet or the ANO.
class ParadeStateScreen extends ConsumerStatefulWidget {
  const ParadeStateScreen({super.key, required this.event});

  final CalendarEvent event;

  @override
  ConsumerState<ParadeStateScreen> createState() => _ParadeStateScreenState();
}

class _ParadeStateScreenState extends ConsumerState<ParadeStateScreen> {
  List<CadetRecord>? _cadets;
  final Map<String, Mark> _marks = {};
  bool _dirty = false;
  bool _saving = false;
  bool _withNames = true;
  StateStyle _style = StateStyle.message;
  String? _error;
  String _query = '';
  String? _prefillNote;
  late final TextEditingController _paradeNo;
  late final TextEditingController _time;
  // Training sessions: who took it and what the cadets did.
  late final TextEditingController _takenBy;
  late final TextEditingController _workDone;
  bool _notesDirty = false;

  String _nextParadeNo() {
    final last = int.tryParse(ref.read(sharedPreferencesProvider)?.getString('parade_no_last') ?? '');
    return widget.event.kind == EventKind.parade && last != null ? '${last + 1}' : '';
  }

  String _defaultTime() {
    final f = DateFormat('HHmm');
    final e = widget.event;
    return e.endsAt != null && e.endsAt!.difference(e.startsAt).inHours < 24
        ? '${f.format(e.startsAt)}-${f.format(e.endsAt!)}'
        : f.format(e.startsAt);
  }

  @override
  void initState() {
    super.initState();
    // Made here, not on first use: a training session never shows the Parade No
    // box, and creating it while the screen closes would use ref too late.
    _paradeNo = TextEditingController(text: _nextParadeNo());
    _time = TextEditingController(text: _defaultTime());
    final notes = TrainingNotes.fromDetails(widget.event.details);
    final me = ref.read(authControllerProvider);
    _takenBy = TextEditingController(
        text: notes.takenBy.isNotEmpty ? notes.takenBy.join('\n') : (_training && me != null && !me.role.isAno ? me.fullName : ''));
    _workDone = TextEditingController(text: notes.workDone);
    _load();
  }

  @override
  void dispose() {
    _paradeNo.dispose();
    _time.dispose();
    _takenBy.dispose();
    _workDone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null) return setState(() => _cadets = const []);
    try {
      final e = widget.event;
      // A session for some years lists only those cadets.
      final cadets = [
        for (final c in await repo.unitCadetList())
          if (e.forAllYears || e.isForYear(c.nccYear(e.startsAt).clamp(1, 3))) c,
      ];
      final saved = await repo.attendanceMarks(widget.event.id);
      final marks = <String, Mark>{...saved};
      String? note;
      if (saved.isEmpty && widget.event.needsResponse) {
        // Start from the roll-call: coming -> present, permission to be absent -> absent.
        try {
          final responses = await ref.read(eventResponsesProvider(widget.event.id).future);
          final members = ref.read(membersProvider);
          final coming = {for (final r in responses) if (r.status == Attendance.coming) r.cadetId};
          final away = {for (final r in responses) if (r.status == Attendance.absent) r.cadetId};
          final (comingIds, _) = matchMembers(members.where((m) => coming.contains(m.id)), cadets);
          final (awayIds, _) = matchMembers(members.where((m) => away.contains(m.id)), cadets);
          for (final id in comingIds) {
            marks[id] = Mark.present;
          }
          for (final id in awayIds) {
            marks[id] = Mark.absent;
          }
          if (comingIds.isNotEmpty || awayIds.isNotEmpty) {
            note = 'Started from the roll-call: ${comingIds.length} said they are coming, ${awayIds.length} have permission. Correct it as they fall in.';
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _cadets = cadets;
        _marks
          ..clear()
          ..addAll(marks);
        _dirty = marks.length != saved.length;
        _prefillNote = note;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is UnitDataFailure ? e.message : '$e');
    }
  }

  void _set(String id, Mark m) => setState(() {
        _marks[id] = m;
        _dirty = true;
      });

  TrainingNotes get _notes =>
      TrainingNotes(takenBy: TrainingNotes.parseNames(_takenBy.text), workDone: _workDone.text.trim());

  Future<bool> _save() async {
    if (!_dirty && !_notesDirty) return true;
    setState(() => _saving = true);
    try {
      final repo = ref.read(unitRepositoryProvider);
      if (_dirty) {
        final cadets = _cadets ?? const <CadetRecord>[];
        // Unmarked cadets are saved as absent, so the record matches the message.
        await repo?.saveAttendance(widget.event.id, {
          for (final c in cadets) c.id: _marks[c.id] ?? Mark.absent,
        });
        if (mounted) setState(() => _dirty = false);
      }
      if (_notesDirty && _training && repo != null) {
        await repo.updateEventDetails(widget.event.id, _notes.toDetails());
        if (mounted) setState(() => _notesDirty = false);
        await ref.read(eventsProvider.notifier).reload(repo);
      }
      return true;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is UnitDataFailure ? e.message : '$e')));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _text() {
    final date = widget.event.startsAt;
    final s = paradeState(_cadets!, _marks, date);
    if (_training && _style == StateStyle.message) {
      return trainingMessage(s,
          type: sessionLabel(widget.event),
          date: date,
          today: ref.read(clockProvider)(),
          forAllYears: widget.event.forAllYears,
          notes: _notes,
          withNames: _withNames);
    }
    return paradeStateText(
      s,
      institute: ref.read(sharedPreferencesProvider)?.getString('roll_institution') ?? 'RVCE',
      date: date,
      paradeNo: _paradeNo.text,
      time: _time.text,
      occasion: widget.event.kind == EventKind.parade || _training ? null : widget.event.title,
      withNames: _withNames,
      style: _style,
      heading: _training ? sessionLabel(widget.event) : 'Parade state',
      forWhom: widget.event.forAllYears ? null : widget.event.yearsLabel,
    );
  }

  bool get _training => widget.event.kind == EventKind.training;

  Future<void> _send({required bool share}) async {
    if (!await _save()) return;
    final no = int.tryParse(_paradeNo.text.trim());
    if (no != null) await ref.read(sharedPreferencesProvider)?.setString('parade_no_last', '$no');
    final text = _text();
    if (share) {
      await SharePlus.instance.share(ShareParams(text: text));
    } else {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('${_training ? 'Attendance' : 'Parade state'} copied. Paste it in the ANO\'s WhatsApp chat.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final cadets = _cadets;
    final e = widget.event;
    final day = e.startsAt;
    Widget body;
    if (_error != null) {
      body = EmptyState(icon: Icons.cloud_off, title: "Couldn't load the cadets", message: _error!,
          action: FilledButton(onPressed: _load, child: const Text('Try again')));
    } else if (cadets == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (cadets.isEmpty) {
      body = const EmptyState(icon: Icons.badge_outlined, title: 'No cadets on record',
          message: 'The CSUO / SUO adds the unit\'s cadets in Cadets → Nominal roll generator (or runs setup file 46).');
    } else {
      final s = paradeState(cadets, _marks, day);
      final unmarked = cadets.where((x) => !_marks.containsKey(x.id)).length;
      final q = _query.toUpperCase();
      const roman = {1: 'I', 2: 'II', 3: 'III'};
      body = ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl), children: [
        Text('${e.title} · ${DateFormat('EEE d MMM yyyy').format(day)}', style: t.titleMedium),
        if (!e.forAllYears)
          Text('For ${e.yearsLabel} only', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        const SizedBox(height: Space.sm),
        _Summary(state: s),
        if (_prefillNote != null) ...[
          const SizedBox(height: Space.sm),
          Text(_prefillNote!, style: t.bodySmall?.copyWith(color: context.status.success)),
        ],
        const SizedBox(height: Space.md),
        Row(children: [
          if (e.kind == EventKind.parade) ...[
            SizedBox(width: 110, child: TextField(controller: _paradeNo, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Parade No', isDense: true))),
            const SizedBox(width: Space.sm),
          ],
          Expanded(child: TextField(controller: _time, decoration: const InputDecoration(labelText: 'Time', hintText: '0700-1200', isDense: true))),
        ]),
        if (_training) ...[
          const SizedBox(height: Space.sm),
          TextField(
            key: const ValueKey('taken-by'),
            controller: _takenBy,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) {
              if (!_notesDirty) setState(() => _notesDirty = true);
            },
            decoration: const InputDecoration(labelText: 'Session taken by', hintText: 'One name per line', isDense: true),
          ),
          const SizedBox(height: Space.sm),
          TextField(
            key: const ValueKey('work-done'),
            controller: _workDone,
            minLines: 3,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (!_notesDirty) setState(() => _notesDirty = true);
            },
            decoration: const InputDecoration(
              labelText: 'What the cadets did',
              hintText: 'e.g. 2 rounds jogging, sprint, shuttle run (20), crunches (30), plank (2 min)…',
              alignLabelWithHint: true,
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: Space.sm),
        Wrap(spacing: Space.sm, runSpacing: Space.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            onPressed: () => setState(() {
              for (final x in cadets) {
                if (!_marks.containsKey(x.id)) _marks[x.id] = Mark.present;
              }
              _dirty = true;
            }),
            icon: const Icon(Icons.done_all),
            label: Text(unmarked > 0 ? 'Mark the other $unmarked present' : 'Everyone marked'),
          ),
          FilterChip(label: const Text('List absent / camp names'), selected: _withNames, onSelected: (v) => setState(() => _withNames = v)),
          ChoiceChip(label: const Text('Message'), selected: _style == StateStyle.message, onSelected: (_) => setState(() => _style = StateStyle.message)),
          ChoiceChip(label: const Text('Table'), selected: _style == StateStyle.table, onSelected: (_) => setState(() => _style = StateStyle.table)),
          TextButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Preview'),
                content: SingleChildScrollView(child: SelectableText(_text(), style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
              ),
            ),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Preview'),
          ),
        ]),
        const SizedBox(height: Space.sm),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Find a cadet'),
        ),
        for (final y in [1, 2, 3])
          for (final w in ['SD', 'SW']) ...[
            () {
              final group = [
                for (final x in cadets)
                  if (x.nccYear(day).clamp(1, 3) == y && x.wing == w && (q.isEmpty || x.name.contains(q) || x.regtNo.contains(q))) x,
              ];
              if (group.isEmpty) return const SizedBox.shrink();
              final cell = s.cells[y]![w]!;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionHeader('${roman[y]} year · $w · P ${cell.presentText()} · A ${cell.absent}'),
                ListCard(children: [
                  for (final x in group)
                    () {
                      final picker = SegmentedButton<Mark>(
                        showSelectedIcon: false,
                        emptySelectionAllowed: true,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        segments: const [
                          ButtonSegment(value: Mark.present, label: Text('P')),
                          ButtonSegment(value: Mark.absent, label: Text('A')),
                          ButtonSegment(value: Mark.camp, label: Text('Camp')),
                          ButtonSegment(value: Mark.excused, label: Text('Ex')),
                        ],
                        selected: {?_marks[x.id]},
                        onSelectionChanged: (sel) => sel.isEmpty ? null : _set(x.id, sel.first),
                      );
                      final who = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.name, style: t.bodyLarge),
                        Text([x.regtNo, if (x.rank != 'CDT') x.rank].join(' · '),
                            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                      ]);
                      // Wide screens: name and buttons side by side; phones: buttons under the name.
                      return Padding(
                        key: ValueKey('mark-${x.id}'),
                        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                        child: LayoutBuilder(builder: (context, box) => box.maxWidth >= 560
                            ? Row(children: [Expanded(child: who), picker])
                            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                who,
                                const SizedBox(height: Space.xs),
                                Align(alignment: Alignment.centerRight, child: picker),
                              ])),
                      );
                    }(),
                ]),
              ]);
            }(),
          ],
        const SizedBox(height: Space.md),
        Text('Unmarked cadets count as absent. "Camp" = away at a camp: counted present, shown as +1. '
            '"Ex" = excused (absent with permission): not counted against the cadet.',
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
      ]);
    }
    return PopScope(
      canPop: !_dirty && !_notesDirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        final nav = Navigator.of(context);
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Save the attendance?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
              FilledButton(
                onPressed: () async {
                  final ok = await _save();
                  if (ctx.mounted) Navigator.pop(ctx, ok);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (leave == true) {
          _dirty = false;
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_training ? 'Training attendance' : 'Parade state'),
          actions: [
            ...eventActions(
              context,
              ref,
              ref.watch(eventsProvider).where((x) => x.id == widget.event.id).firstOrNull ?? widget.event,
              onDeleted: () {
                if (!mounted) return;
                // Nothing left to save: leave without the "save?" question.
                setState(() {
                  _dirty = false;
                  _notesDirty = false;
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) Navigator.of(context).pop();
                });
              },
            ),
            if (_dirty)
              TextButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save')),
          ],
        ),
        body: body,
        bottomNavigationBar: cadets == null || cadets.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
                  child: Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _send(share: true),
                        icon: const Icon(Icons.share),
                        label: const Text('Share'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : () => _send(share: false),
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy for WhatsApp'),
                      ),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }
}

/// The table as on the paper form.
class _Summary extends StatelessWidget {
  const _Summary({required this.state});

  final ParadeState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    Widget cell(String s, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Text(s, textAlign: TextAlign.center, style: head ? t.labelMedium : t.bodyMedium),
        );
    TableRow row(String yr, StateCell sd, StateCell sw, StateCell tot, {bool bold = false}) => TableRow(
          decoration: bold ? BoxDecoration(color: c.surfaceContainerHigh) : null,
          children: [
            cell(yr, head: true),
            cell(sd.presentText()), cell(sd.absent.toString().padLeft(2, '0')),
            cell(sw.presentText()), cell(sw.absent.toString().padLeft(2, '0')),
            cell('${tot.present}'.padLeft(2, '0')), cell(tot.absent.toString().padLeft(2, '0')),
          ],
        );
    final s = state;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.sm),
        child: Column(children: [
          Table(
            border: TableBorder.symmetric(inside: BorderSide(color: c.outlineVariant)),
            children: [
              TableRow(children: [
                cell('Year', head: true), cell('SD P', head: true), cell('SD A', head: true),
                cell('SW P', head: true), cell('SW A', head: true), cell('Tot P', head: true), cell('Tot A', head: true),
              ]),
              for (final (y, r) in [(1, 'I'), (2, 'II'), (3, 'III')]) row(r, s.cells[y]!['SD']!, s.cells[y]!['SW']!, s.row(y)),
              row('Total', s.wing('SD'), s.wing('SW'), s.total, bold: true),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text('On ground ${s.total.ground} · In camp ${s.total.camp} · Present ${s.total.present} · Absent ${s.total.absent}'
              '${s.total.excused > 0 ? ' · Excused ${s.total.excused}' : ''} · Strength ${s.strength}',
              style: t.labelMedium, textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
