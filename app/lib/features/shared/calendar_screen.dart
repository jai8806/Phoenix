import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../data/models/comms.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/training.dart';
import 'widgets.dart';

/// Unit calendar. Cadets read it; admins can add events.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key, required this.editable});

  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);
    final byMonth = <String, List<CalendarEvent>>{};
    for (final e in events) {
      byMonth.putIfAbsent(DateFormat('MMMM yyyy').format(e.startsAt), () => []).add(e);
    }

    final body = PageBody(children: [
      if (editable)
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (_) => const EventFormDialog()),
            icon: const Icon(Icons.add),
            label: const Text('Add event'),
          ),
        ),
      if (events.isEmpty)
        const EmptyState(icon: Icons.event_available, title: 'Nothing scheduled',
            message: 'Upcoming parades, camps and exams will appear here.'),
      for (final entry in byMonth.entries) ...[
        SectionHeader(entry.key),
        ListCard(children: [for (final e in entry.value) EventTile(e)]),
      ],
    ]);

    // Inside the Command Center the shell already provides the app bar.
    return editable ? body : Scaffold(appBar: AppBar(title: const Text('Calendar')), body: body);
  }
}

/// Seniors and the ANO edit any event; 2nd / 3rd year trainers edit training sessions.
bool canEditEvent(AppUser? u, CalendarEvent e) =>
    u != null && (u.role.canAdminister || (e.kind == EventKind.training && u.canRunTraining));

/// Trainers delete only the sessions they started.
bool canDeleteEvent(AppUser? u, CalendarEvent e) =>
    u != null && (u.role.canAdminister || (e.kind == EventKind.training && u.canRunTraining && e.createdBy == u.id));

/// Edit and delete buttons for an app bar.
List<Widget> eventActions(BuildContext context, WidgetRef ref, CalendarEvent e, {VoidCallback? onDeleted}) {
  final me = ref.watch(authControllerProvider);
  return [
    if (canEditEvent(me, e))
      IconButton(
        tooltip: e.kind == EventKind.training ? 'Edit session' : 'Edit event',
        icon: const Icon(Icons.edit_outlined),
        onPressed: () => showDialog<void>(context: context, builder: (_) => EventFormDialog(existing: e)),
      ),
    if (canDeleteEvent(me, e))
      IconButton(
        tooltip: e.kind == EventKind.training ? 'Delete session' : 'Delete event',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => confirmDeleteEvent(context, ref, e, onDeleted: onDeleted),
      ),
  ];
}

Future<void> confirmDeleteEvent(BuildContext context, WidgetRef ref, CalendarEvent e, {VoidCallback? onDeleted}) async {
  final session = e.kind == EventKind.training;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(session ? 'Delete this session?' : 'Delete this event?'),
      content: Text('"${e.title}" on ${DateFormat('d MMM yyyy').format(e.startsAt)} will be removed for everyone, '
          'with its attendance and replies. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(eventsProvider.notifier).remove(e.id);
    onDeleted?.call();
    messenger.showSnackBar(SnackBar(content: Text(session ? 'Session deleted.' : 'Event deleted.')));
  } catch (err) {
    messenger.showSnackBar(SnackBar(content: Text(err is UnitDataFailure ? err.message : "Couldn't delete it. Try again.")));
  }
}

/// Adds an event, or edits [existing] (an event or a training session).
class EventFormDialog extends ConsumerStatefulWidget {
  const EventFormDialog({super.key, this.existing});

  final CalendarEvent? existing;

  @override
  ConsumerState<EventFormDialog> createState() => _EventFormDialogState();
}

class _EventFormDialogState extends ConsumerState<EventFormDialog> {
  CalendarEvent? get _old => widget.existing;
  late final _title = TextEditingController(text: _old?.title ?? '');
  late final _location = TextEditingController(text: _old?.location ?? '');
  late final _details = TextEditingController(text: _old?.details ?? '');
  late bool _rollCall = _old?.needsResponse ?? true;
  late int _closeHoursBefore = _initialClose(); // 0 = until it starts
  late EventKind _kind = _old?.kind ?? EventKind.parade;
  late DateTime _date = _old?.startsAt ?? ref.read(clockProvider)().add(const Duration(days: 1));
  late TimeOfDay _time = _old == null ? const TimeOfDay(hour: 7, minute: 0) : TimeOfDay.fromDateTime(_old!.startsAt);
  late String _trainingType = _old?.trainingType ?? trainingTypes.first;
  late final Set<int> _years = _old == null || _old!.forAllYears ? {1, 2, 3} : {..._old!.forYears!};
  String? _titleError;

  int _initialClose() {
    final o = _old;
    if (o == null) return 12;
    if (o.respondBy == null) return 0;
    final h = o.startsAt.difference(o.respondBy!).inHours;
    return h >= 18 ? 24 : (h >= 6 ? 12 : 0);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _details.dispose();
    super.dispose();
  }

  bool _busy = false;
  String? _saveError;

  bool get _training => _kind == EventKind.training;

  Future<void> _save() async {
    final title = _title.text.trim().isEmpty && _training ? _trainingType : _title.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Add a title, e.g. "Parade" or "ATC briefing"');
      return;
    }
    if (_training && _years.isEmpty) {
      setState(() => _saveError = 'Pick at least one year.');
      return;
    }
    setState(() {
      _busy = true;
      _saveError = null;
    });
    final starts = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    final now = ref.read(clockProvider)();
    var closes = starts.subtract(Duration(hours: _closeHoursBefore));
    if (!closes.isAfter(now)) closes = starts; // too late for the chosen cut-off: replies stay open until it starts
    final rollCall = _rollCall && !_training;
    final event = CalendarEvent(
      id: _old?.id ?? 'e${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      kind: _kind,
      startsAt: starts,
      endsAt: _old?.endsAt,
      location: _location.text.trim().isEmpty ? null : _location.text.trim(),
      details: _details.text.trim().isEmpty ? null : _details.text.trim(),
      needsResponse: rollCall,
      respondBy: rollCall && _closeHoursBefore > 0 ? closes : null,
      trainingType: _training ? _trainingType : null,
      forYears: _training && _years.length < 3 ? (_years.toList()..sort()) : null,
      createdBy: _old?.createdBy,
    );
    try {
      final events = ref.read(eventsProvider.notifier);
      _old == null ? await events.add(event) : await events.edit(event);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _saveError = e is UnitDataFailure ? e.message : "Couldn't save it. Try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.read(clockProvider)();
    final admin = ref.watch(authControllerProvider)?.role.canAdminister ?? false;
    final editing = _old != null;
    final types = {...trainingTypes, _trainingType}.toList();
    final first = editing && _old!.startsAt.isBefore(now) ? _old!.startsAt : now.subtract(const Duration(days: 1));
    return AlertDialog(
      title: Text(editing ? (_training ? 'Edit session' : 'Edit event') : 'Add event'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _title,
            autofocus: !editing,
            onChanged: (_) => setState(() => _titleError = null),
            decoration: InputDecoration(labelText: 'Title', errorText: _titleError),
          ),
          const SizedBox(height: Space.md),
          // Trainers only ever handle training sessions.
          if (admin)
            DropdownButtonFormField<EventKind>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final k in EventKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
              onChanged: (k) => setState(() => _kind = k ?? _kind),
            ),
          if (_training) ...[
            if (admin) const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _trainingType,
              decoration: const InputDecoration(labelText: 'Training'),
              items: [for (final t in types) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (t) => setState(() => _trainingType = t ?? _trainingType),
            ),
            const SizedBox(height: Space.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: Space.sm, children: [
                for (final y in [1, 2, 3])
                  FilterChip(
                    label: Text('${const {1: '1st', 2: '2nd', 3: '3rd'}[y]} years'),
                    selected: _years.contains(y),
                    onSelected: (v) => setState(() => v ? _years.add(y) : _years.remove(y)),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(DateFormat('d MMM yyyy').format(_date)),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: first,
                    lastDate: now.add(const Duration(days: 730)),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(_time.format(context)),
                onPressed: () async {
                  final picked = await showTimePicker(context: context, initialTime: _time);
                  if (picked != null) setState(() => _time = picked);
                },
              ),
            ),
          ]),
          const SizedBox(height: Space.md),
          TextField(controller: _location, decoration: const InputDecoration(labelText: 'Location (optional)')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _details,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: _training ? 'Notes (optional)' : 'Message for cadets (optional)',
              hintText: _training ? 'Who took it, what was done…' : 'Dress code, what to bring, reporting time…',
            ),
          ),
          if (!_training) ...[
            const SizedBox(height: Space.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ask cadets to confirm'),
              subtitle: const Text("Cadets reply \"I'll be there\" or give a reason. You get the count and the list."),
              value: _rollCall,
              onChanged: (v) => setState(() => _rollCall = v),
            ),
            if (_rollCall)
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(spacing: Space.sm, runSpacing: Space.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('Replies close', style: Theme.of(context).textTheme.bodyMedium),
                  for (final (h, label) in const [(0, 'when it starts'), (12, '12 h before'), (24, '24 h before')])
                    ChoiceChip(label: Text(label), selected: _closeHoursBefore == h, onSelected: (_) => setState(() => _closeHoursBefore = h)),
                ]),
              ),
          ],
          if (_saveError != null) ...[
            const SizedBox(height: Space.md),
            Text(_saveError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ])),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _save, child: Text(editing ? 'Save changes' : 'Add event')),
      ],
    );
  }
}
