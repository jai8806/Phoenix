import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files/save_file.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/cadet_record.dart';
import '../../data/models/comms.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/event_report.dart';
import '../../domain/parade_state.dart';
import '../../domain/report_docx.dart';
import 'widgets.dart';

const _headerPath = 'letterhead/header.jpg';
const _footerPath = 'letterhead/footer.jpg';

final reportsProvider = FutureProvider.autoDispose<List<EventReport>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  return repo == null ? const [] : repo.reports();
});

/// The unit's event reports: start one, continue a draft, make the Word file.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final command = user?.isCommand ?? false;
    final reports = ref.watch(reportsProvider);
    final live = ref.watch(unitRepositoryProvider) != null;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    Future<void> open(EventReport? r) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReportEditorScreen(report: r)));
      ref.invalidate(reportsProvider);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Event reports'),
        actions: [
          if (command && live)
            IconButton(
              tooltip: 'Letterhead',
              icon: const Icon(Icons.badge_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LetterheadScreen())),
            ),
        ],
      ),
      floatingActionButton: live
          ? FloatingActionButton.extended(onPressed: () => open(null), icon: const Icon(Icons.add), label: const Text('New report'))
          : null,
      body: !live
          ? const EmptyState(icon: Icons.description_outlined, title: 'Sign in to write reports',
              message: 'Event reports are saved for your unit, with photos, so they need your unit account.')
          : reports.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyState(icon: Icons.cloud_off, title: "Couldn't load the reports",
                  message: e is UnitDataFailure ? e.message : '$e. If this keeps happening, ask the admin to run setup file 55.',
                  action: FilledButton(onPressed: () => ref.invalidate(reportsProvider), child: const Text('Try again'))),
              data: (list) => ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 96), children: [
                Text('Answer a few questions and add photos. Phoenix writes the report in the unit\'s format, '
                    'with the letterhead, as a Word file.', style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                const SizedBox(height: Space.md),
                if (list.isEmpty)
                  const EmptyState(icon: Icons.description_outlined, title: 'No reports yet', message: 'Tap New report after an event.')
                else
                  ListCard(children: [
                    for (final r in list)
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(r.title),
                        subtitle: Text([
                          reportDate(r.data.dateFrom, r.data.dateTo),
                          '${r.data.totalStrength} cadets',
                          '${r.data.photos.length} photo${r.data.photos.length == 1 ? '' : 's'}',
                          if (!r.data.hasText) 'draft',
                        ].where((x) => x.isNotEmpty).join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(r),
                      ),
                  ]),
              ]),
            ),
    );
  }
}

/// Upload the letterhead header and footer images once (CSUO, SUO, ANO).
class LetterheadScreen extends ConsumerStatefulWidget {
  const LetterheadScreen({super.key});

  @override
  ConsumerState<LetterheadScreen> createState() => _LetterheadScreenState();
}

class _LetterheadScreenState extends ConsumerState<LetterheadScreen> {
  Uint8List? _header, _footer;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(unitRepositoryProvider);
    final h = await repo?.downloadUnitFile(_headerPath);
    final f = await repo?.downloadUnitFile(_footerPath);
    if (mounted) {
      setState(() {
        _header = h;
        _footer = f;
        _loading = false;
      });
    }
  }

  Future<void> _pick(String path) async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    final file = picked.firstOrNull;
    if (file == null) return;
    final bytes = await file.xFile.readAsBytes();
    try {
      await ref.read(unitRepositoryProvider)!.uploadUnitFile(path, bytes, file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      setState(() {
        if (path == _headerPath) {
          _header = bytes;
        } else {
          _footer = bytes;
        }
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e is UnitDataFailure ? e.message : '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    Widget slot(String title, String hint, Uint8List? img, String path) => Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: t.titleMedium),
              Text(hint, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              const SizedBox(height: Space.md),
              if (img != null)
                Container(color: Colors.white, padding: const EdgeInsets.all(Space.xs), child: Image.memory(img))
              else
                Text('Not set yet', style: t.bodyMedium?.copyWith(color: c.error)),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(onPressed: () => _pick(path), icon: const Icon(Icons.upload), label: Text(img == null ? 'Upload image' : 'Replace')),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Report letterhead')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [
              Text('These go at the top and bottom of every page of every report. Only the CSUO, SUO and ANO can change them.',
                  style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
              const SizedBox(height: Space.md),
              slot('Header', 'The RVCE / National Cadet Corps strip with the logos and ANO contact.', _header, _headerPath),
              slot('Footer', '"Rashtreeya Sikshana Samithi Trust · Go, change the world".', _footer, _footerPath),
              if (_error != null) Text(_error!, style: t.bodyMedium?.copyWith(color: c.error)),
            ]),
    );
  }
}

/// Fill in a report: the event, what happened, participants, photos; then the
/// report text (written offline, optionally polished by the AI) and the Word file.
class ReportEditorScreen extends ConsumerStatefulWidget {
  const ReportEditorScreen({super.key, this.report});
  final EventReport? report;

  @override
  ConsumerState<ReportEditorScreen> createState() => _ReportEditorScreenState();
}

class _ReportEditorScreenState extends ConsumerState<ReportEditorScreen> {
  late final ReportData _d = widget.report == null ? ReportData() : ReportData.fromJson(widget.report!.data.toJson());
  late String? _id = widget.report?.id;
  final _photoBytes = <String, Uint8List>{};
  final _controllers = <String, TextEditingController>{};
  bool _dirty = false, _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPhotos() async {
    final repo = ref.read(unitRepositoryProvider);
    for (final p in _d.photos) {
      final b = await repo?.downloadUnitFile(p.path);
      if (b != null && mounted) setState(() => _photoBytes[p.path] = b);
    }
  }

  TextEditingController _c(String key, String value) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: value));

  /// Refreshes the text boxes of the report text after it is (re)written.
  void _syncTextFields() {
    for (final (k, v) in [
      ('introduction', _d.introduction),
      ('objectives', _d.objectives.join('\n')),
      ('conduct', _d.conduct),
      ('outcome', _d.outcome),
      ('conclusion', _d.conclusion),
    ]) {
      _controllers[k]?.text = v;
    }
    for (final (i, r) in _d.itinerary.indexed) {
      _controllers['it_t$i']?.text = r.time;
      _controllers['it_p$i']?.text = r.plan;
      _controllers['it_r$i']?.text = r.remarks;
    }
  }

  String get _title {
    final t = _d.activityName.trim().isEmpty ? _d.coverTitle.trim() : _d.activityName.trim();
    return t.isEmpty ? 'Untitled report' : t;
  }

  Future<bool> _save({bool quiet = false}) async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null) return false;
    try {
      _id = await repo.saveReport(_id, _title, _d);
      if (mounted) {
        setState(() {
          _dirty = false;
          if (!quiet) _status = 'Saved';
        });
      }
      return true;
    } catch (e) {
      if (mounted) setState(() => _status = e is UnitDataFailure ? e.message : "Couldn't save: $e");
      return false;
    }
  }

  void _changed(VoidCallback f) => setState(() {
        f();
        _dirty = true;
        _status = null;
      });

  Future<void> _addPhotos() async {
    if (_id == null && !await _save(quiet: true)) return;
    final files = await ImagePicker().pickMultiImage(maxWidth: 1800, imageQuality: 82);
    if (files.isEmpty) return;
    setState(() => _busy = true);
    try {
      for (final f in files) {
        final bytes = await f.readAsBytes();
        final path = 'reports/$_id/${DateTime.now().microsecondsSinceEpoch}.jpg';
        await ref.read(unitRepositoryProvider)!.uploadUnitFile(path, bytes, 'image/jpeg');
        _photoBytes[path] = bytes;
        _d.photos.add(ReportPhoto(path: path));
      }
      _dirty = true;
      await _save(quiet: true);
    } catch (e) {
      setState(() => _status = e is UnitDataFailure ? e.message : "Couldn't add the photo: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromAttendance() async {
    final events = ref.read(eventsProvider).where((e) => !e.startsAt.isAfter(DateTime.now())).toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    final marks = await ref.read(allAttendanceProvider.future);
    final taken = events.where((e) => (marks[e.id] ?? const {}).isNotEmpty).take(30).toList();
    if (!mounted) return;
    if (taken.isEmpty) {
      setState(() => _status = 'No event with attendance yet. Take attendance on the event first, or add cadets below.');
      return;
    }
    final picked = await showModalBottomSheet<CalendarEvent>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(children: [
        for (final e in taken)
          ListTile(
            title: Text(e.title),
            subtitle: Text(DateFormat('EEE d MMM yyyy').format(e.startsAt)),
            onTap: () => Navigator.pop(context, e),
          ),
      ]),
    );
    if (picked == null) return;
    final cadets = await ref.read(unitCadetListProvider.future);
    final m = marks[picked.id]!;
    _changed(() {
      _d.participants = sortParticipants([
        for (final c in cadets)
          if (m[c.id] == Mark.present || m[c.id] == Mark.camp) _participant(c),
      ]);
      if (_d.activityName.trim().isEmpty) _d.activityName = picked.title;
      _d.dateFrom ??= picked.startsAt;
      _controllers['activityName']?.text = _d.activityName;
    });
  }

  ReportParticipant _participant(CadetRecord c) => ReportParticipant(rank: c.rank, name: titleCaseName(c.name), regtNo: c.regtNo);

  Future<void> _pickCadets() async {
    final cadets = await ref.read(unitCadetListProvider.future);
    if (!mounted) return;
    final chosen = {for (final p in _d.participants) p.regtNo};
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CadetPicker(cadets: cadets, chosen: chosen),
    );
    if (result == null) return;
    _changed(() {
      final keep = [for (final p in _d.participants) if (result.contains(p.regtNo)) p];
      final have = {for (final p in keep) p.regtNo};
      _d.participants = sortParticipants([
        ...keep,
        for (final c in cadets)
          if (result.contains(c.regtNo) && !have.contains(c.regtNo)) _participant(c),
      ]);
    });
  }

  Future<void> _pasteList() async {
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final ctl = TextEditingController();
        return AlertDialog(
          title: const Text('Add cadets'),
          content: TextField(
            controller: ctl,
            maxLines: 8,
            decoration: const InputDecoration(hintText: 'One per line: Rank, Name, Regimental number\nCDT, Ravi Kumar, KA2025SDIA0000001'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Add')),
          ],
        );
      },
    );
    if (text == null || text.trim().isEmpty) return;
    final added = <ReportParticipant>[];
    for (final line in text.split('\n')) {
      final parts = [for (final p in line.split(RegExp(r'[,\t]'))) p.trim()];
      if (parts.join().isEmpty) continue;
      if (parts.length >= 3) {
        added.add(ReportParticipant(rank: parts[0].toUpperCase(), name: parts[1], regtNo: parts[2]));
      } else if (parts.length == 2) {
        added.add(ReportParticipant(rank: 'CDT', name: parts[0], regtNo: parts[1]));
      } else {
        added.add(ReportParticipant(rank: 'CDT', name: parts[0], regtNo: ''));
      }
    }
    _changed(() => _d.participants = sortParticipants([..._d.participants, ...added]));
  }

  void _write() {
    if (_d.hasText) {
      showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Write the report again?'),
          content: const Text('The report text is rewritten from your answers. Edits you made to it are replaced.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Rewrite')),
          ],
        ),
      ).then((ok) {
        if (ok == true) _changed(() => writeReportText(_d, overwrite: true));
        _syncTextFields();
      });
    } else {
      _changed(() => writeReportText(_d));
      _syncTextFields();
    }
  }

  Future<void> _polish() async {
    if (!_d.hasText) writeReportText(_d);
    setState(() {
      _busy = true;
      _status = 'The AI is polishing the report…';
    });
    try {
      final input = _d.toJson()..remove('photos')..remove('participants');
      input['strength'] = _d.totalStrength;
      final j = await ref.read(unitRepositoryProvider)!.polishReport(input);
      _changed(() {
        _d.introduction = '${j['introduction']}';
        _d.objectives = [for (final o in (j['objectives'] as List? ?? const [])) '$o'];
        _d.conduct = '${j['conduct'] ?? _d.conduct}';
        _d.outcome = '${j['outcome'] ?? _d.outcome}';
        _d.conclusion = '${j['conclusion'] ?? _d.conclusion}';
        final it = (j['itinerary'] as List? ?? const []);
        if (it.isNotEmpty) _d.itinerary = [for (final r in it) ItineraryRow.fromJson(Map<String, dynamic>.from(r as Map))];
        _status = 'Polished by the AI. Check it, then make the Word report.';
      });
      _syncTextFields();
    } catch (e) {
      setState(() => _status = e is UnitDataFailure ? e.message : "Couldn't polish: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeWord() async {
    if (!_d.hasText) {
      writeReportText(_d);
      _syncTextFields();
    }
    setState(() {
      _busy = true;
      _status = 'Making the report…';
    });
    try {
      await _save(quiet: true);
      final repo = ref.read(unitRepositoryProvider)!;
      final header = await repo.downloadUnitFile(_headerPath);
      final footer = await repo.downloadUnitFile(_footerPath);
      final photos = <DocImage>[];
      for (final p in _d.photos) {
        final b = _photoBytes[p.path] ?? await repo.downloadUnitFile(p.path);
        if (b != null) photos.add(DocImage(b));
      }
      final bytes = buildReportDocx(_d,
          header: header == null ? null : DocImage(header), footer: footer == null ? null : DocImage(footer), photos: photos);
      final name = _title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      await saveOrShareFile(bytes,
          fileName: '${name.isEmpty ? 'Event' : name} Report.docx',
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          subject: '$_title report');
      if (mounted) {
        setState(() => _status = header == null
            ? 'Report made. No letterhead set yet: the CSUO / SUO can upload it from Event reports → Letterhead.'
            : 'Report made.');
      }
    } catch (e) {
      if (mounted) setState(() => _status = "Couldn't make the report: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String key, String label, String value, ValueChanged<String> onChanged,
          {String? hint, int lines = 1, TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: TextField(
          controller: _c(key, value),
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : TextInputType.text),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => _changed(() => onChanged(v)),
          decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: lines > 1),
        ),
      );

  Widget _section(String title, String hint, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (hint.isNotEmpty)
              Text(hint, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: Space.md),
            ...children,
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final admin = ref.watch(authControllerProvider)?.role.canAdminister ?? false;
    final d = _d;
    Future<void> pickDate(bool from) async {
      final picked = await showDatePicker(
        context: context,
        initialDate: (from ? d.dateFrom : d.dateTo) ?? d.dateFrom ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 1, 12, 31),
      );
      if (picked != null) _changed(() => from ? d.dateFrom = picked : d.dateTo = picked);
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        final nav = Navigator.of(context);
        if (await _save(quiet: true)) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          actions: [
            if (_dirty) TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
            if (_id != null)
              PopupMenuButton<String>(
                onSelected: (_) async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete this report?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  final repo = ref.read(unitRepositoryProvider)!;
                  try {
                    for (final p in d.photos) {
                      await repo.deleteUnitFile(p.path);
                    }
                    await repo.deleteReport(_id!);
                    _dirty = false;
                    if (context.mounted) Navigator.of(context).pop();
                  } catch (e) {
                    setState(() => _status = e is UnitDataFailure ? e.message : '$e');
                  }
                },
                itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete report'))],
              ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 120), children: [
          _section('1. The event', '', [
            _field('activityName', 'Event name', d.activityName, (v) => d.activityName = v, hint: 'e.g. Rashtriya Ekta Diwas'),
            _field('coverTitle', 'Title on the cover (optional)', d.coverTitle, (v) => d.coverTitle = v,
                hint: 'e.g. Rashtriya Ekta Diwas Celebrations'),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => pickDate(true),
                  icon: const Icon(Icons.event),
                  label: Text(d.dateFrom == null ? 'Date' : DateFormat('d MMM yyyy').format(d.dateFrom!)),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => pickDate(false),
                  icon: const Icon(Icons.event_repeat),
                  label: Text(d.dateTo == null ? 'Last day (if more)' : DateFormat('d MMM yyyy').format(d.dateTo!)),
                ),
              ),
            ]),
            const SizedBox(height: Space.sm),
            _field('venue', 'Venue', d.venue, (v) => d.venue = v),
            _field('city', 'City', d.city, (v) => d.city = v),
            Wrap(spacing: Space.sm, children: [
              for (final m in ['Offline', 'Online'])
                ChoiceChip(label: Text(m), selected: d.mode == m, onSelected: (_) => _changed(() => d.mode = m)),
            ]),
            const SizedBox(height: Space.sm),
            _field('organizer', 'Organizer', d.organizer, (v) => d.organizer = v),
            _field('purpose', 'Purpose of the event', d.purpose, (v) => d.purpose = v, lines: 2,
                hint: 'e.g. To promote national unity, create awareness about Sardar Patel and instil discipline'),
          ]),
          _section('2. What happened', 'Write simply; Phoenix turns it into report language.', [
            Row(children: [
              Expanded(child: _field('rt', 'Reporting', d.reportingTime, (v) => d.reportingTime = v, hint: '0830')),
              const SizedBox(width: Space.sm),
              Expanded(child: _field('st', 'Started', d.startTime, (v) => d.startTime = v, hint: '0930')),
              const SizedBox(width: Space.sm),
              Expanded(child: _field('et', 'Ended', d.endTime, (v) => d.endTime = v, hint: '1030')),
            ]),
            _field('activities', 'What did the cadets do?', d.activities, (v) => d.activities = v, lines: 3,
                hint: 'e.g. Cadets ran around the campus as the Run for Unity, then took the unity pledge.'),
            _field('alongWith', 'Done with (other colleges / units)', d.alongWith, (v) => d.alongWith = v, hint: 'e.g. RVU cadets'),
            _field('addressedBy', 'Who addressed the cadets / chief guest', d.addressedBy, (v) => d.addressedBy = v,
                hint: 'e.g. Lt. Dr Ajay K M (ANO of NCC RVCE)'),
            _field('outcomeNotes', 'What did the event achieve?', d.outcomeNotes, (v) => d.outcomeNotes = v, lines: 2),
          ]),
          _section('3. Participants (${d.participants.length})', 'For Annexure II. Senior ranks are listed first.', [
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              if (admin) OutlinedButton.icon(onPressed: _fromAttendance, icon: const Icon(Icons.fact_check_outlined), label: const Text('From attendance')),
              if (admin) OutlinedButton.icon(onPressed: _pickCadets, icon: const Icon(Icons.group_add_outlined), label: const Text('Pick cadets')),
              OutlinedButton.icon(onPressed: _pasteList, icon: const Icon(Icons.playlist_add), label: const Text('Type / paste')),
            ]),
            const SizedBox(height: Space.sm),
            for (final (i, p) in d.participants.indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Text('${i + 1}', style: t.labelMedium),
                title: Text('${p.rank} ${p.name}'),
                subtitle: p.regtNo.isEmpty ? null : Text(p.regtNo),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _changed(() => d.participants.removeAt(i)),
                ),
              ),
            _field('strength', 'Total strength (if different from the list)', d.strength?.toString() ?? '',
                (v) => d.strength = int.tryParse(v.trim()), keyboard: TextInputType.number),
          ]),
          _section('4. Photos (${d.photos.length})', 'Two to a row in the report.', [
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              for (final p in d.photos)
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    child: SizedBox(
                      width: 104,
                      height: 78,
                      child: _photoBytes[p.path] == null
                          ? Container(color: c.surfaceContainerHighest, child: const Icon(Icons.image_outlined))
                          : Image.memory(_photoBytes[p.path]!, fit: BoxFit.cover),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Remove photo',
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () async {
                        _changed(() => d.photos.remove(p));
                        await ref.read(unitRepositoryProvider)?.deleteUnitFile(p.path).then((_) {}, onError: (_) {});
                      },
                    ),
                  ),
                ]),
              OutlinedButton.icon(onPressed: _busy ? null : _addPhotos, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Add photos')),
            ]),
          ]),
          _section('5. Report text', 'Phoenix writes it from your answers. Edit anything before making the Word file.', [
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              FilledButton.tonalIcon(onPressed: _busy ? null : _write, icon: const Icon(Icons.edit_note), label: Text(d.hasText ? 'Write again' : 'Write the report')),
              OutlinedButton.icon(onPressed: _busy ? null : _polish, icon: const Icon(Icons.auto_awesome), label: const Text('Polish with AI')),
            ]),
            if (d.hasText) ...[
              const SizedBox(height: Space.md),
              _field('introduction', 'Introduction', d.introduction, (v) => d.introduction = v, lines: 3),
              _field('objectives', 'Objectives (one per line)', d.objectives.join('\n'),
                  (v) => d.objectives = [for (final l in v.split('\n')) if (l.trim().isNotEmpty) l.trim()], lines: 3),
              _field('conduct', 'Conduct of the activity', d.conduct, (v) => d.conduct = v, lines: 5),
              _field('outcome', 'Outcome', d.outcome, (v) => d.outcome = v, lines: 2),
              _field('conclusion', 'Conclusion', d.conclusion, (v) => d.conclusion = v, lines: 2),
              Text('Itinerary (Annexure I)', style: t.labelLarge),
              const SizedBox(height: Space.xs),
              for (final (i, r) in d.itinerary.indexed)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 92, child: _field('it_t$i', 'Time', r.time, (v) => d.itinerary[i] = ItineraryRow(time: v, plan: d.itinerary[i].plan, remarks: d.itinerary[i].remarks))),
                  const SizedBox(width: Space.xs),
                  SizedBox(width: 92, child: _field('it_p$i', 'Plan', r.plan, (v) => d.itinerary[i] = ItineraryRow(time: d.itinerary[i].time, plan: v, remarks: d.itinerary[i].remarks))),
                  const SizedBox(width: Space.xs),
                  Expanded(child: _field('it_r$i', 'Remarks', r.remarks, (v) => d.itinerary[i] = ItineraryRow(time: d.itinerary[i].time, plan: d.itinerary[i].plan, remarks: v))),
                  IconButton(tooltip: 'Remove row', icon: const Icon(Icons.close, size: 18), onPressed: () => _changed(() => d.itinerary.removeAt(i))),
                ]),
              TextButton.icon(
                onPressed: () => _changed(() => d.itinerary.add(const ItineraryRow(time: '', plan: '', remarks: ''))),
                icon: const Icon(Icons.add),
                label: const Text('Add a row'),
              ),
            ],
          ]),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(_status!, style: t.bodyMedium?.copyWith(color: c.primary)),
            ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
            child: FilledButton.icon(
              onPressed: _busy || d.activityName.trim().isEmpty ? null : _makeWord,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.description),
              label: Text(d.activityName.trim().isEmpty ? 'Enter the event name first' : 'Make Word report'),
            ),
          ),
        ),
      ),
    );
  }
}

class _CadetPicker extends StatefulWidget {
  const _CadetPicker({required this.cadets, required this.chosen});
  final List<CadetRecord> cadets;
  final Set<String> chosen;

  @override
  State<_CadetPicker> createState() => _CadetPickerState();
}

class _CadetPickerState extends State<_CadetPicker> {
  late final Set<String> _chosen = {...widget.chosen};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toUpperCase();
    final list = [for (final c in widget.cadets) if (q.isEmpty || c.name.contains(q) || c.regtNo.contains(q)) c];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (_, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Row(children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Find a cadet'),
              ),
            ),
            const SizedBox(width: Space.sm),
            FilledButton(onPressed: () => Navigator.pop(context, _chosen), child: Text('Done (${_chosen.length})')),
          ]),
        ),
        Expanded(
          child: ListView(controller: scroll, children: [
            for (final c in list)
              CheckboxListTile(
                dense: true,
                value: _chosen.contains(c.regtNo),
                title: Text('${c.rank} ${titleCaseName(c.name)}'),
                subtitle: Text(c.regtNo),
                onChanged: (v) => setState(() => v == true ? _chosen.add(c.regtNo) : _chosen.remove(c.regtNo)),
              ),
          ]),
        ),
      ]),
    );
  }
}
