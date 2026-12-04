
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/files/save_file.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/cadet_record.dart';
import '../../data/models/comms.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/doc_filler.dart';
import '../../domain/nominal_roll.dart';
import '../shared/event_screen.dart';
import '../shared/widgets.dart';

String _norm(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Which cadet records belong to these app members (by regimental number,
/// else by name). Returns the matched record ids and the members not found.
(Set<String>, List<String>) matchMembers(Iterable<AppUser> members, List<CadetRecord> records) {
  final byRegt = {for (final r in records) _norm(r.regtNo): r.id};
  final byName = {for (final r in records) _norm(r.name): r.id};
  final ids = <String>{};
  final missed = <String>[];
  for (final m in members) {
    final id = (m.regimentalNo == null ? null : byRegt[_norm(m.regimentalNo!)]) ?? byName[_norm(m.fullName)];
    id == null ? missed.add(m.fullName) : ids.add(id);
  }
  return (ids, missed);
}

/// Nominal roll generator: pick cadets (or everyone coming to an event) and
/// get the roll as an Excel file in the unit's format. ANO, CSUO, SUO only.
class NominalRollScreen extends ConsumerStatefulWidget {
  const NominalRollScreen({super.key, this.eventId, this.forCampDocs = false});

  /// Opened for camp documents: says what to do first.
  final bool forCampDocs;

  /// Start from this event's roll-call (everyone who said they are coming).
  final String? eventId;

  @override
  ConsumerState<NominalRollScreen> createState() => _NominalRollScreenState();
}

class _NominalRollScreenState extends ConsumerState<NominalRollScreen> {
  final Set<String> _selected = {};
  int? _year; // 1, 2, 3 or null for all
  final Set<String> _wings = {'SD', 'SW'};
  String _query = '';
  CalendarEvent? _event;
  String? _rollNote; // what the last roll-call pick found

  @override
  void initState() {
    super.initState();
    if (widget.eventId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final e = ref.read(eventsProvider).where((e) => e.id == widget.eventId).firstOrNull;
        if (e != null) await _fromRollCall(e);
      });
    }
  }

  Future<void> _fromRollCall(CalendarEvent e) async {
    final records = ref.read(cadetRecordsProvider).value ?? const <CadetRecord>[];
    try {
      final responses = await ref.read(eventResponsesProvider(e.id).future);
      final members = ref.read(membersProvider);
      final coming = {for (final r in responses) if (r.status == Attendance.coming) r.cadetId};
      final (ids, missed) = matchMembers(members.where((m) => coming.contains(m.id)), records);
      if (!mounted) return;
      setState(() {
        _event = e;
        _selected
          ..clear()
          ..addAll(ids);
        _year = null;
        _rollNote = '${ids.length} coming to "${e.title}" ticked.'
            '${missed.isEmpty ? '' : ' Not found in the records (add them with +): ${missed.join(', ')}.'}';
      });
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
    }
  }

  Future<void> _pickEvent() async {
    final now = ref.read(clockProvider)();
    final events = ref.read(eventsProvider).where((e) => e.needsResponse && e.startsAt.isAfter(now.subtract(const Duration(days: 30)))).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final e = await showModalBottomSheet<CalendarEvent>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => events.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(Space.xl),
              child: EmptyState(icon: Icons.event_busy, title: 'No roll-calls', message: 'Add an event with "Ask cadets to confirm" first.'),
            )
          : ListView(shrinkWrap: true, children: [
              for (final e in events)
                ListTile(
                  leading: const Icon(Icons.how_to_reg_outlined),
                  title: Text(e.title),
                  subtitle: Text(DateFormat('EEE d MMM yyyy').format(e.startsAt)),
                  onTap: () => Navigator.pop(ctx, e),
                ),
            ]),
    );
    if (e != null) await _fromRollCall(e);
  }

  Future<void> _edit(CadetRecord? c) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditCadetSheet(record: c),
    );
  }

  Future<void> _generate(List<CadetRecord> chosen) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GenerateSheet(cadets: chosen, event: _event),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider);
    final async = ref.watch(cadetRecordsProvider);
    final now = ref.watch(clockProvider)();
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    if (me == null || me.unitId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.forCampDocs ? 'Camp documents' : 'Nominal roll')),
        body: const EmptyState(icon: Icons.lock_outline, title: 'Join your unit first',
            message: "Nominal rolls and camp documents use your unit's cadet records."),
      );
    }
    // Every cadet can make rolls and camp documents; only the ANO, CSUO and SUO change the records.
    final canEdit = me.isCommand;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.forCampDocs ? 'Camp documents' : 'Nominal roll'),
        actions: [
          if (canEdit) IconButton(tooltip: 'Add a cadet', icon: const Icon(Icons.person_add_alt), onPressed: () => _edit(null)),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off,
          title: "Couldn't load the records",
          message: e is UnitDataFailure ? e.message : '$e',
          action: FilledButton(onPressed: () => ref.read(cadetRecordsProvider.notifier).reload(), child: const Text('Try again')),
        ),
        data: (records) {
          final q = _norm(_query);
          final shown = rollOrder(records.where((r) =>
              (_year == null || r.nccYear(now) == _year) &&
              _wings.contains(r.wing) &&
              (q.isEmpty || _norm(r.name).contains(q) || _norm(r.regtNo).contains(q))));
          final chosen = rollOrder(records.where((r) => _selected.contains(r.id)));
          final counts = {for (final y in [1, 2, 3]) y: records.where((r) => r.nccYear(now) == y).length};
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl), children: [
                Text(
                  widget.forCampDocs
                      ? 'Tick the cadets going to the camp (or take a roll-call\'s "coming" list), then tap Camp documents '
                          'at the bottom and upload the blank form the unit sent.'
                      : '${records.length} cadets on record. Tick who goes, or take everyone coming to a roll-call, '
                          'then make the roll in the unit\'s Excel format.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: Space.md),
                OutlinedButton.icon(
                  onPressed: _pickEvent,
                  icon: const Icon(Icons.how_to_reg_outlined),
                  label: Text(_event == null ? 'Take the "coming" list from a roll-call' : 'From roll-call: ${_event!.title}'),
                ),
                if (_rollNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(_rollNote!, style: t.bodySmall?.copyWith(color: context.status.success)),
                  ),
                const SizedBox(height: Space.md),
                SegmentedButton<int?>(
                  segments: [
                    ButtonSegment(value: null, label: Text('All ${records.length}')),
                    for (final y in [1, 2, 3]) ButtonSegment(value: y, label: Text('${['1st', '2nd', '3rd'][y - 1]} ${counts[y]}')),
                  ],
                  selected: {_year},
                  onSelectionChanged: (s) => setState(() => _year = s.first),
                ),
                const SizedBox(height: Space.sm),
                Row(children: [
                  for (final w in ['SD', 'SW']) ...[
                    FilterChip(
                      label: Text(w),
                      selected: _wings.contains(w),
                      onSelected: (on) => setState(() => on ? _wings.add(w) : (_wings.length > 1 ? _wings.remove(w) : null)),
                    ),
                    const SizedBox(width: Space.sm),
                  ],
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Name or regt no.'),
                    ),
                  ),
                ]),
                const SizedBox(height: Space.sm),
                Row(children: [
                  Expanded(child: Text('${shown.length} shown', style: t.labelMedium)),
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => setState(() => _selected.addAll(shown.map((r) => r.id))),
                    child: const Text('Tick all shown'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: _selected.isEmpty ? null : () => setState(_selected.clear),
                    child: const Text('Clear'),
                  ),
                ]),
                if (records.isEmpty)
                  const EmptyState(icon: Icons.badge_outlined, title: 'No cadet records yet',
                      message: 'Run setup file 46 in Supabase, or ask the CSUO / SUO to add cadets.')
                else
                  ListCard(children: [
                    for (final r in shown)
                      CheckboxListTile(
                        value: _selected.contains(r.id),
                        onChanged: (v) => setState(() => v == true ? _selected.add(r.id) : _selected.remove(r.id)),
                        title: Text(r.name),
                        subtitle: Text([
                          r.regtNo,
                          r.wing,
                          '${['1st', '2nd', '3rd'].elementAtOrNull(r.nccYear(now) - 1) ?? 'Batch ${r.enrolYear}'} year',
                          if (r.rank != 'CDT') r.rank,
                        ].join(' · ')),
                        secondary: canEdit ? IconButton(tooltip: 'Edit ${r.name}', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(r)) : null,
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                  ]),
                const SizedBox(height: Space.md),
                Text('Only the ANO, CSUO and SUO can see these details. Share rolls only with the unit office.',
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ]),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
                child: chosen.isEmpty
                    ? const SizedBox(
                        width: double.infinity,
                        child: FilledButton(onPressed: null, child: Text('Tick cadets to make a roll or camp documents')),
                      )
                    : Row(children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _generate(chosen),
                            icon: const Icon(Icons.table_view),
                            label: Text('Nominal roll (${chosen.length})'),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              showDragHandle: true,
                              builder: (_) => CampDocsSheet(cadets: chosen),
                            ),
                            icon: const Icon(Icons.description_outlined),
                            label: const Text('Camp documents'),
                          ),
                        ),
                      ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _GenerateSheet extends ConsumerStatefulWidget {
  const _GenerateSheet({required this.cadets, this.event});

  final List<CadetRecord> cadets;
  final CalendarEvent? event;

  @override
  ConsumerState<_GenerateSheet> createState() => _GenerateSheetState();
}

class _GenerateSheetState extends ConsumerState<_GenerateSheet> {
  late final _title = TextEditingController(text: widget.event == null ? 'NOMINAL ROLL OF ' : 'NOMINAL ROLL OF ${widget.event!.title.toUpperCase()}');
  late final _institution = TextEditingController(text: _pref('roll_institution') ?? 'RVCE');
  late final _unit = TextEditingController(text: _pref('roll_unit') ?? '6 KAR BN');
  late final _govt = TextEditingController(text: _pref('roll_govt') ?? 'PVT');
  late final _camp = TextEditingController(text: widget.event?.title.toUpperCase() ?? '');
  static const _cocTitle = 'NOMINAL ROLL - 3 KAR BN NCC';
  RollFormat _format = RollFormat.unitSample;
  bool _busy = false;

  String? _pref(String k) => ref.read(sharedPreferencesProvider)?.getString(k);

  @override
  void dispose() {
    for (final c in [_title, _institution, _unit, _govt, _camp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _make() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    setState(() => _busy = true);
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs?.setString('roll_institution', _institution.text.trim());
      await prefs?.setString('roll_unit', _unit.text.trim());
      await prefs?.setString('roll_govt', _govt.text.trim());
      final bytes = buildNominalRoll(
        title: title,
        format: _format,
        cadets: widget.cadets,
        settings: RollSettings(institution: _institution.text.trim(), unit: _unit.text.trim(), govtPvt: _govt.text.trim()),
        camp: _camp.text,
      );
      final name = _format.hasCampLine && _camp.text.trim().isNotEmpty ? 'NR ${_camp.text.trim()}' : title;
      final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      await saveOrShareFile(
        bytes,
        fileName: '${safe.isEmpty ? 'Nominal roll' : safe}.xlsx',
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        subject: title,
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't make the file: $e")));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final missing = missingFor(_format, widget.cadets);
    final sd = widget.cadets.where((r) => r.wing == 'SD').length;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Nominal roll', style: t.titleLarge),
          Text('${widget.cadets.length} cadets · SD $sd · SW ${widget.cadets.length - sd}', style: t.bodySmall),
          const SizedBox(height: Space.md),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Title (first row)', hintText: 'NOMINAL ROLL OF ALC V - NOV/DEC 2026'),
          ),
          const SizedBox(height: Space.md),
          Text('Format', style: t.labelLarge),
          RadioGroup<RollFormat>(
            groupValue: _format,
            onChanged: (v) => setState(() {
              _format = v ?? _format;
              // The COC sheet has its own title; the camp goes on the line below.
              final t = _title.text.trim();
              if (_format.hasCampLine && (t.isEmpty || t.startsWith('NOMINAL ROLL OF'))) _title.text = _cocTitle;
              if (!_format.hasCampLine && t == _cocTitle) {
                _title.text = widget.event == null ? 'NOMINAL ROLL OF ' : 'NOMINAL ROLL OF ${widget.event!.title.toUpperCase()}';
              }
            }),
            child: Column(children: [
              for (final f in RollFormat.values)
                RadioListTile<RollFormat>(value: f, contentPadding: EdgeInsets.zero, dense: true, title: Text(f.label)),
            ]),
          ),
          if (_format.hasCampLine) ...[
            TextField(
              key: const ValueKey('roll-camp'),
              controller: _camp,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Camp (second row)', hintText: 'CATC-II, 3 KAR BN, 10-19 DEC 2026'),
            ),
            const SizedBox(height: Space.sm),
          ],
          Row(children: [
            Expanded(child: TextField(controller: _institution, decoration: const InputDecoration(labelText: 'Institution'))),
            const SizedBox(width: Space.sm),
            Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unit'))),
            const SizedBox(width: Space.sm),
            SizedBox(width: 90, child: TextField(controller: _govt, decoration: const InputDecoration(labelText: 'Govt/Pvt'))),
          ]),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.sm),
              decoration: BoxDecoration(color: c.errorContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(Radii.sm)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Empty in the records (left blank in the roll):', style: t.labelMedium),
                for (final e in missing.entries)
                  Text('${e.key}: ${e.value.length > 4 ? '${e.value.take(4).join(', ')} +${e.value.length - 4} more' : e.value.join(', ')}',
                      style: t.bodySmall),
              ]),
            ),
          ],
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _make,
              icon: const Icon(Icons.ios_share),
              label: Text(_busy ? 'Making…' : 'Make Excel file and share'),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text('Send it only to the unit office. It holds Aadhaar and bank details.', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

class _EditCadetSheet extends ConsumerStatefulWidget {
  const _EditCadetSheet({this.record});

  final CadetRecord? record;

  @override
  ConsumerState<_EditCadetSheet> createState() => _EditCadetSheetState();
}

class _EditCadetSheetState extends ConsumerState<_EditCadetSheet> {
  late final Map<String, TextEditingController> _text = {
    for (final f in cadetFields)
      if (f.kind != FieldKind.choice && f.kind != FieldKind.yesNo)
        f.key: TextEditingController(text: _initial(f)),
  };
  late final Map<String, Object?> _picked = {
    for (final f in cadetFields)
      if (f.kind == FieldKind.choice || f.kind == FieldKind.yesNo) f.key: widget.record?.data[f.key] ?? (f.key == 'rank' ? 'CDT' : null),
  };
  bool _saving = false;
  String? _error;

  String _initial(CadetField f) {
    final r = widget.record;
    if (r == null) return f.key == 'enrol_year' ? '${DateTime.now().year}' : '';
    if (f.kind == FieldKind.date) {
      final d = r.date(f.key);
      return d == null ? '' : DateFormat('dd/MM/yyyy').format(d);
    }
    return r.text(f.key) ?? '';
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final changes = <String, Object?>{};
    for (final f in cadetFields) {
      if (_picked.containsKey(f.key)) {
        changes[f.key] = _picked[f.key];
        continue;
      }
      final v = _text[f.key]!.text.trim();
      switch (f.kind) {
        case FieldKind.date:
          if (v.isEmpty) {
            changes[f.key] = null;
          } else {
            try {
              changes[f.key] = DateFormat('dd/MM/yyyy').parseStrict(v).toIso8601String().substring(0, 10);
            } catch (_) {
              return setState(() => _error = '${f.label}: write it as dd/mm/yyyy.');
            }
          }
        case FieldKind.number:
          changes[f.key] = v.isEmpty ? null : int.tryParse(v);
        case FieldKind.digits:
          changes[f.key] = v.isEmpty ? null : v.replaceAll(RegExp(r'\s'), '');
        default:
          changes[f.key] = v.isEmpty ? null : v;
      }
    }
    final regt = (changes['regt_no'] as String? ?? '').toUpperCase();
    if (!RegExp(r'^KA\d{4}S[DW]').hasMatch(regt)) return setState(() => _error = 'Regimental No. looks wrong (e.g. KA2026SDIA9990790).');
    if ((changes['name'] as String? ?? '').isEmpty) return setState(() => _error = 'Write the name.');
    changes['regt_no'] = regt;
    changes['name'] = (changes['name'] as String).toUpperCase();
    changes['wing'] ??= regt.substring(6, 8);
    changes['enrol_year'] ??= int.tryParse(regt.substring(2, 6));
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(cadetRecordsProvider.notifier).save(widget.record?.id, changes);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is UnitDataFailure ? e.message : '$e';
        });
      }
    }
  }

  Future<void> _remove() async {
    final r = widget.record!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${r.name}?'),
        content: const Text('For a cadet who left NCC. Their details are deleted from Phoenix.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(cadetRecordsProvider.notifier).remove(r.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          child: Row(children: [
            Expanded(child: Text(widget.record?.name ?? 'Add a cadet', style: t.titleLarge, overflow: TextOverflow.ellipsis)),
            if (widget.record != null)
              TextButton.icon(onPressed: _remove, icon: const Icon(Icons.person_remove_outlined), label: const Text('Left NCC')),
          ]),
        ),
        Expanded(
          child: ListView(padding: EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom), children: [
            for (final f in cadetFields)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: switch (f.kind) {
                  FieldKind.choice => DropdownButtonFormField<String>(
                      initialValue: f.choices.contains(_picked[f.key]) ? _picked[f.key] as String : null,
                      decoration: InputDecoration(labelText: f.label, isDense: true),
                      items: [for (final ch in f.choices) DropdownMenuItem(value: ch, child: Text(ch))],
                      onChanged: (v) => setState(() => _picked[f.key] = v),
                    ),
                  FieldKind.yesNo => Row(children: [
                      Expanded(child: Text(f.label, style: t.bodyMedium)),
                      SegmentedButton<bool>(
                        emptySelectionAllowed: true,
                        segments: const [ButtonSegment(value: true, label: Text('Yes')), ButtonSegment(value: false, label: Text('No'))],
                        selected: {if (_picked[f.key] is bool) _picked[f.key] as bool},
                        onSelectionChanged: (s) => setState(() => _picked[f.key] = s.isEmpty ? null : s.first),
                      ),
                    ]),
                  _ => TextField(
                      controller: _text[f.key],
                      minLines: f.kind == FieldKind.multiline ? 2 : 1,
                      maxLines: f.kind == FieldKind.multiline ? 4 : 1,
                      keyboardType: switch (f.kind) {
                        FieldKind.digits || FieldKind.number => TextInputType.number,
                        FieldKind.date => TextInputType.datetime,
                        _ => TextInputType.text,
                      },
                      inputFormatters: f.kind == FieldKind.number ? [FilteringTextInputFormatter.digitsOnly] : null,
                      decoration: InputDecoration(
                        labelText: f.label,
                        isDense: true,
                        hintText: f.kind == FieldKind.date ? 'dd/mm/yyyy' : null,
                      ),
                    ),
                },
              ),
            if (_error != null) Text(_error!, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.md),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save')),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Entry card for the Command Center (shown to the ANO, CSUO and SUO).
class NominalRollCard extends ConsumerWidget {
  const NominalRollCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authControllerProvider);
    if (me == null || me.unitId == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: Icon(Icons.table_view, color: Theme.of(context).colorScheme.primary),
        title: const Text('Nominal roll generator'),
        subtitle: const Text('Pick cadets or a roll-call, get the roll in the unit\'s Excel format'),
        trailing: Icon(Icons.chevron_right, color: context.status.success),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NominalRollScreen())),
      ),
    );
  }
}


/// Fill the blank camp documents the unit sent (camp form, AJI appendices)
/// for the ticked cadets. Everything happens on the phone.
class CampDocsSheet extends ConsumerStatefulWidget {
  const CampDocsSheet({super.key, required this.cadets});

  final List<CadetRecord> cadets;

  @override
  ConsumerState<CampDocsSheet> createState() => _CampDocsSheetState();
}

class _CampDocsSheetState extends ConsumerState<CampDocsSheet> {
  String? _fileName;
  Uint8List? _bytes;
  String? _error;
  bool _busy = false;
  DocFillResult? _result;
  final _campName = TextEditingController();
  final _place = TextEditingController();
  final _dates = TextEditingController();
  final _validity = TextEditingController();
  late final _unit = TextEditingController(text: _pref('doc_unit') ?? '6 KARNATAKA BATTALION NCC');
  late final _group = TextEditingController(text: _pref('doc_group') ?? "NCC GROUP HQ 'A' BENGALURU");
  late final _dte = TextEditingController(text: _pref('doc_dte') ?? 'KARNATAKA AND GOA DTE');
  late final _institution = TextEditingController(text: _pref('doc_institution') ?? 'RV COLLEGE OF ENGINEERING');
  late final _contact = TextEditingController(text: _pref('doc_contact') ?? '');
  late final _instType = TextEditingController(text: _pref('doc_inst_type') ?? '');

  String? _pref(String k) => ref.read(sharedPreferencesProvider)?.getString(k);

  @override
  void dispose() {
    for (final c in [_campName, _place, _dates, _validity, _unit, _group, _dte, _institution, _contact, _instType]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['docx', 'doc']);
    final f = picked.firstOrNull;
    if (f == null) return;
    if (f.name.toLowerCase().endsWith('.doc')) {
      return setState(() => _error = 'That is an old Word file (.doc). Open it in Word or Google Docs and save / download it as .docx, then pick that.');
    }
    Uint8List? bytes;
    try {
      bytes = await f.xFile.readAsBytes();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _fileName = f.name;
      _bytes = bytes;
      _result = null;
      if (bytes == null) _error = "Couldn't read that file. Try saving it to the phone first.";
    });
  }

  Future<void> _fill() async {
    final bytes = _bytes;
    if (bytes == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      for (final (k, c) in [('doc_unit', _unit), ('doc_group', _group), ('doc_dte', _dte), ('doc_institution', _institution),
        ('doc_contact', _contact), ('doc_inst_type', _instType)]) {
        await prefs?.setString(k, c.text.trim());
      }
      final result = fillDocument(
        bytes,
        widget.cadets,
        DocFillSettings(
          unit: _unit.text.trim(),
          group: _group.text.trim(),
          dte: _dte.text.trim(),
          institution: _institution.text.trim(),
          contact: _contact.text.trim(),
          institutionType: _instType.text.trim(),
          validity: _validity.text.trim(),
          place: _place.text.trim(),
          dates: _dates.text.trim(),
          campName: _campName.text.trim(),
        ),
      );
      setState(() => _result = result);
      final base = (_fileName ?? 'Camp documents').replaceFirst(RegExp(r'\.docx$', caseSensitive: false), '');
      await saveOrShareFile(
        result.bytes,
        fileName: '$base - filled.docx',
        mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        subject: '$base - filled',
      );
    } catch (e) {
      setState(() => _error = e is DocFillFailure ? e.message : "Couldn't fill it: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final r = _result;
    Widget field(TextEditingController ctl, String label, {String? hint}) => Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: TextField(controller: ctl, decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Camp documents', style: t.titleLarge),
          Text('${widget.cadets.length} cadet${widget.cadets.length == 1 ? '' : 's'} · '
              'upload the blank Word file the unit sent (camp form, AJI with its appendices).', style: t.bodySmall),
          const SizedBox(height: Space.md),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.upload_file),
            label: Text(_fileName ?? 'Choose the blank document (.docx)'),
          ),
          const SizedBox(height: Space.md),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('This camp (optional)'),
            subtitle: const Text('Filled where the form has blanks for them'),
            children: [
              field(_campName, 'Camp / competition name', hint: 'e.g. SARDAR PATEL NARMADA TREK'),
              field(_place, 'Place ("being held at")', hint: 'e.g. GNLA, RAJPIPLA'),
              field(_dates, 'Dates ("wef")', hint: 'e.g. 25 Nov to 02 Dec 2026'),
              field(_validity, 'Identity card valid from', hint: 'e.g. 14 DEC TO 25 DEC 2026'),
            ],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Unit details'),
            subtitle: Text('${_unit.text} · ${_institution.text}', maxLines: 1, overflow: TextOverflow.ellipsis),
            children: [
              field(_unit, 'Unit'),
              field(_group, 'Group HQ'),
              field(_dte, 'Directorate'),
              field(_institution, 'Institution'),
              field(_contact, 'Principal / ANO contact number'),
              field(_instType, 'State Govt / Govt Aided / Self Financing / FSFS'),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.sm),
            Text(_error!, style: t.bodySmall?.copyWith(color: c.error)),
          ],
          if (r != null) ...[
            const SizedBox(height: Space.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.sm),
              decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.sm)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  [
                    if (r.cadetPages > 0) '${r.cadetPages} page${r.cadetPages == 1 ? '' : 's'} filled for each cadet',
                    if (r.listTables > 0) '${r.listTables} nominal-roll table${r.listTables == 1 ? '' : 's'} filled',
                    if (r.cadetPages == 0 && r.listTables == 0) 'No cadet blanks recognised: unit details only',
                  ].join(' · '),
                  style: t.labelLarge,
                ),
                const SizedBox(height: 2),
                Text('Filled: ${r.filled.join(', ')}', style: t.bodySmall),
                if (r.missing.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Left blank (not in the records yet):', style: t.labelMedium?.copyWith(color: context.status.warning)),
                  for (final e in r.missing.entries)
                    Text('${e.key}: ${e.value.length > 3 ? '${e.value.take(3).join(', ')} +${e.value.length - 3}' : e.value.join(', ')}',
                        style: t.bodySmall),
                ],
                const SizedBox(height: 4),
                Text('Signatures, dates and witnesses are left for signing. Check the file in Word before printing.',
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ]),
            ),
          ],
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _bytes == null || _busy ? null : _fill,
              icon: const Icon(Icons.auto_fix_high),
              label: Text(_busy ? 'Filling…' : (r == null ? 'Fill and share' : 'Fill again and share')),
            ),
          ),
        ]),
      ),
    );
  }
}
