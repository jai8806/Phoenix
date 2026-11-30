import 'package:intl/intl.dart';

/// A cadet on the report's attendance list (Annexure II).
class ReportParticipant {
  const ReportParticipant({required this.rank, required this.name, required this.regtNo});
  final String rank, name, regtNo;

  Map<String, Object?> toJson() => {'rank': rank, 'name': name, 'regt_no': regtNo};
  factory ReportParticipant.fromJson(Map<String, dynamic> j) =>
      ReportParticipant(rank: '${j['rank'] ?? 'CDT'}', name: '${j['name'] ?? ''}', regtNo: '${j['regt_no'] ?? ''}');
}

/// One line of the itinerary (Annexure I).
class ItineraryRow {
  const ItineraryRow({required this.time, required this.plan, required this.remarks});
  final String time, plan, remarks;

  Map<String, Object?> toJson() => {'time': time, 'plan': plan, 'remarks': remarks};
  factory ItineraryRow.fromJson(Map<String, dynamic> j) =>
      ItineraryRow(time: '${j['time'] ?? ''}', plan: '${j['plan'] ?? ''}', remarks: '${j['remarks'] ?? ''}');
}

/// A photo in the unit's file store, with an optional caption.
class ReportPhoto {
  const ReportPhoto({required this.path, this.caption = ''});
  final String path, caption;

  Map<String, Object?> toJson() => {'path': path, 'caption': caption};
  factory ReportPhoto.fromJson(Map<String, dynamic> j) => ReportPhoto(path: '${j['path']}', caption: '${j['caption'] ?? ''}');
}

/// A saved report: its title and data, shared within the unit.
class EventReport {
  const EventReport({required this.id, required this.title, required this.data, this.createdBy, this.updatedAt});
  final String id, title;
  final ReportData data;
  final String? createdBy;
  final DateTime? updatedAt;
}

/// Everything in an event report: the cadet's answers, and the report text
/// written from them (editable before the Word file is made).
class ReportData {
  ReportData({
    this.coverTitle = '',
    this.activityName = '',
    this.organizer = 'NCC RVCE',
    this.venue = 'R V College of Engineering',
    this.city = 'Bangalore',
    this.dateFrom,
    this.dateTo,
    this.mode = 'Offline',
    this.purpose = '',
    this.reportingTime = '',
    this.startTime = '',
    this.endTime = '',
    this.addressedBy = '',
    this.alongWith = '',
    this.activities = '',
    this.outcomeNotes = '',
    this.strength,
    List<ReportParticipant>? participants,
    List<ItineraryRow>? itinerary,
    List<ReportPhoto>? photos,
    this.introduction = '',
    List<String>? objectives,
    this.conduct = '',
    this.outcome = '',
    this.conclusion = '',
  })  : participants = participants ?? [],
        itinerary = itinerary ?? [],
        photos = photos ?? [],
        objectives = objectives ?? [];

  // The event
  String coverTitle; // "Rashtriya Ekta Diwas Celebrations"
  String activityName; // "Rashtriya Ekta Diwas"
  String organizer, venue, city, mode, purpose;
  DateTime? dateFrom, dateTo;

  // What happened (the cadet's answers)
  String reportingTime, startTime, endTime, addressedBy, alongWith, activities, outcomeNotes;

  /// Total strength, when it differs from the attendance list.
  int? strength;
  List<ReportParticipant> participants;
  List<ItineraryRow> itinerary;
  List<ReportPhoto> photos;

  // The report text
  String introduction, conduct, outcome, conclusion;
  List<String> objectives;

  int get totalStrength => strength ?? participants.length;
  bool get hasText => introduction.trim().isNotEmpty;

  Map<String, Object?> toJson() => {
        'cover_title': coverTitle,
        'activity_name': activityName,
        'organizer': organizer,
        'venue': venue,
        'city': city,
        'date_from': dateFrom?.toIso8601String(),
        'date_to': dateTo?.toIso8601String(),
        'mode': mode,
        'purpose': purpose,
        'reporting_time': reportingTime,
        'start_time': startTime,
        'end_time': endTime,
        'addressed_by': addressedBy,
        'along_with': alongWith,
        'activities': activities,
        'outcome_notes': outcomeNotes,
        'strength': strength,
        'participants': [for (final p in participants) p.toJson()],
        'itinerary': [for (final r in itinerary) r.toJson()],
        'photos': [for (final p in photos) p.toJson()],
        'introduction': introduction,
        'objectives': objectives,
        'conduct': conduct,
        'outcome': outcome,
        'conclusion': conclusion,
      };

  factory ReportData.fromJson(Map<String, dynamic> j) {
    String s(String k) => '${j[k] ?? ''}';
    DateTime? d(String k) => j[k] == null ? null : DateTime.tryParse('${j[k]}');
    List<Map<String, dynamic>> list(String k) => [for (final x in (j[k] as List?) ?? const []) Map<String, dynamic>.from(x as Map)];
    return ReportData(
      coverTitle: s('cover_title'),
      activityName: s('activity_name'),
      organizer: j['organizer'] == null ? 'NCC RVCE' : s('organizer'),
      venue: j['venue'] == null ? 'R V College of Engineering' : s('venue'),
      city: j['city'] == null ? 'Bangalore' : s('city'),
      dateFrom: d('date_from'),
      dateTo: d('date_to'),
      mode: j['mode'] == null ? 'Offline' : s('mode'),
      purpose: s('purpose'),
      reportingTime: s('reporting_time'),
      startTime: s('start_time'),
      endTime: s('end_time'),
      addressedBy: s('addressed_by'),
      alongWith: s('along_with'),
      activities: s('activities'),
      outcomeNotes: s('outcome_notes'),
      strength: (j['strength'] as num?)?.toInt(),
      participants: [for (final p in list('participants')) ReportParticipant.fromJson(p)],
      itinerary: [for (final r in list('itinerary')) ItineraryRow.fromJson(r)],
      photos: [for (final p in list('photos')) ReportPhoto.fromJson(p)],
      introduction: s('introduction'),
      objectives: [for (final o in (j['objectives'] as List?) ?? const []) '$o'],
      conduct: s('conduct'),
      outcome: s('outcome'),
      conclusion: s('conclusion'),
    );
  }
}

// ---------------------------------------------------------------------------
// Formatting, as in the unit's reports
// ---------------------------------------------------------------------------

/// "31 October 2026", or "28 – 30 October 2026" for several days.
String reportDate(DateTime? from, DateTime? to) {
  if (from == null) return '';
  final f = DateFormat('d MMMM yyyy');
  if (to == null || !to.isAfter(from) || _sameDay(from, to)) return f.format(from);
  if (from.month == to.month && from.year == to.year) return '${from.day} – ${f.format(to)}';
  return '${f.format(from)} – ${f.format(to)}';
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "31st October 2026".
String ordinalDate(DateTime d) {
  final n = d.day;
  final suffix = n >= 11 && n <= 13 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th';
  return '$n$suffix ${DateFormat('MMMM yyyy').format(d)}';
}

/// "1 Day", "3 Days".
String reportDuration(DateTime? from, DateTime? to) {
  if (from == null) return '';
  final days = to == null ? 1 : DateTime(to.year, to.month, to.day).difference(DateTime(from.year, from.month, from.day)).inDays + 1;
  return days <= 1 ? '1 Day' : '$days Days';
}

/// "2026-2027": the academic year (from July) of [d].
String academicYear(DateTime? d) {
  final x = d ?? DateTime.now();
  final start = x.month >= 7 ? x.year : x.year - 1;
  return '$start-${start + 1}';
}

/// "8:30", "08.30 am", "2 pm", "1430" -> "0830" / "1400" / "1430".
String militaryTime(String t) {
  final s = t.trim().toLowerCase().replaceAll('hrs', '').replaceAll('hours', '').trim();
  if (s.isEmpty) return '';
  final m = RegExp(r'^(\d{1,2})(?:[:.]?(\d{2}))?\s*(am|pm)?$').firstMatch(s);
  if (m == null) return t.trim();
  var h = int.parse(m.group(1)!);
  final min = int.tryParse(m.group(2) ?? '') ?? 0;
  if (m.group(3) == 'pm' && h < 12) h += 12;
  if (m.group(3) == 'am' && h == 12) h = 0;
  if (h > 23 || min > 59) return t.trim();
  return '${h.toString().padLeft(2, '0')}${min.toString().padLeft(2, '0')}';
}

/// Cadet records keep names in capitals: "NANDAN NANIYAPPA B" -> "Nandan Naniyappa B".
String titleCaseName(String n) => n
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) => w.length <= 2 && w == w.toUpperCase() ? w : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
    .join(' ');

const _rankOrder = ['CSUO', 'SUO', 'JUO', 'CSM', 'CQMS', 'SGT', 'CPL', 'LCPL', 'CDT'];

/// Senior ranks first, as on the unit's attendance lists, then by regimental number.
List<ReportParticipant> sortParticipants(List<ReportParticipant> ps) {
  int r(ReportParticipant p) {
    final i = _rankOrder.indexOf(p.rank.toUpperCase());
    return i < 0 ? _rankOrder.length : i;
  }

  return [...ps]..sort((a, b) => r(a) != r(b) ? r(a).compareTo(r(b)) : a.regtNo.compareTo(b.regtNo));
}

// ---------------------------------------------------------------------------
// Writing the report from the answers (offline, no AI)
// ---------------------------------------------------------------------------

String _sentence(String s) {
  var t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty) return t;
  t = '${t[0].toUpperCase()}${t.substring(1)}';
  return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
}

String _lowerFirst(String s) => s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

/// The purpose split into objectives: "to promote unity, create awareness and
/// instil discipline" -> "Promote unity." / "Create awareness." / "Instil discipline."
List<String> objectivesFrom(String purpose) {
  final p = purpose.trim().replaceAll(RegExp(r'[.]$'), '');
  if (p.isEmpty) return const [];
  final lines = [for (final l in p.split(RegExp(r'\n|;|•'))) if (l.trim().isNotEmpty) l.trim()];
  if (lines.length > 1) return [for (final l in lines) _sentence(l.replaceFirst(RegExp(r'^(to|and)\s+', caseSensitive: false), ''))];
  // One sentence: a new objective starts where a chunk begins with an action word.
  final chunks = p.split(RegExp(r',\s*|\s+and\s+(?=to\s)', caseSensitive: false));
  final out = <String>[];
  for (final raw in chunks) {
    final c = raw.trim().replaceFirst(RegExp(r'^and\s+', caseSensitive: false), '');
    if (c.isEmpty) continue;
    final start = c.replaceFirst(RegExp(r'^to\s+', caseSensitive: false), '').split(' ').first.toLowerCase();
    if (out.isEmpty || _actions.contains(start)) {
      out.add(c.replaceFirst(RegExp(r'^to\s+', caseSensitive: false), ''));
    } else {
      out[out.length - 1] = '${out.last}, $c';
    }
  }
  return [for (final o in out) _sentence(o)];
}

const _actions = {
  'promote', 'create', 'instil', 'instill', 'inculcate', 'encourage', 'develop', 'build', 'spread', 'raise', 'foster',
  'make', 'improve', 'honour', 'honor', 'pay', 'celebrate', 'commemorate', 'educate', 'motivate', 'strengthen', 'enhance',
  'learn', 'give', 'provide', 'help', 'serve', 'support', 'take', 'generate', 'remember', 'mark', 'observe', 'train',
  'teach', 'showcase', 'demonstrate', 'bring', 'connect', 'contribute', 'clean', 'plant', 'donate', 'protect', 'save',
};

/// Writes the introduction, objectives, conduct, outcome and conclusion in the
/// unit's report style, and a default itinerary, from the cadet's answers.
/// Text the cadet already edited is kept unless [overwrite].
void writeReportText(ReportData d, {bool overwrite = false}) {
  final name = d.activityName.trim().isEmpty ? 'event' : d.activityName.trim();
  final when = d.dateFrom == null ? '' : ' on ${ordinalDate(d.dateFrom!)}';
  final purpose = d.purpose.trim().replaceAll(RegExp(r'[.]$'), '').replaceFirst(RegExp(r'^to\s+', caseSensitive: false), '');
  final rt = militaryTime(d.reportingTime), st = militaryTime(d.startTime), et = militaryTime(d.endTime);
  final first = d.activities.trim().isEmpty ? '' : _sentence(d.activities.trim().split(RegExp(r'(?<=[.!?])\s+')).first);

  if (overwrite || d.introduction.trim().isEmpty) {
    d.introduction = [
      'The NCC Unit of R.V. College of Engineering conducted the $name$when'
          '${d.venue.trim().isEmpty ? '' : ' at ${d.venue.trim()}'}.',
      if (purpose.isNotEmpty) 'The activity was organized with the objective to ${_lowerFirst(purpose)}.',
      if (first.isNotEmpty) first,
    ].join(' ');
  }
  if (overwrite || d.objectives.isEmpty) d.objectives = objectivesFrom(d.purpose);

  if (overwrite || d.conduct.trim().isEmpty) {
    final paras = <String>[
      [
        'The participating NCC cadets assembled${rt.isEmpty ? '' : ' at $rt Hrs'} at the venue and were briefed regarding the objectives and conduct of the activity.',
        if (st.isNotEmpty) 'Following the briefing and necessary coordination, the $name commenced at approximately $st Hrs.',
      ].join(' '),
      [
        if (d.alongWith.trim().isNotEmpty) 'The activity was carried out in collaboration with ${d.alongWith.trim()}.',
        if (d.activities.trim().isNotEmpty) _sentence(d.activities.trim()),
        if (d.addressedBy.trim().isNotEmpty) '${_sentence(d.addressedBy.trim()).replaceFirst(RegExp(r'\.$'), '')} addressed the cadets.',
      ].join(' '),
      if (_hhmm(st) && _hhmm(et))
        'The activity was conducted for approximately ${_minutes(st, et)} and was concluded at $et Hrs.'
      else if (et.isNotEmpty)
        'The activity was concluded at $et Hrs.',
    ];
    d.conduct = paras.where((p) => p.trim().isNotEmpty).join('\n\n');
  }

  if (overwrite || d.outcome.trim().isEmpty) {
    d.outcome = [
      'The event was successfully conducted with the active participation of ${d.totalStrength > 0 ? '${d.totalStrength} ' : ''}NCC cadets.',
      if (d.outcomeNotes.trim().isNotEmpty) _sentence(d.outcomeNotes.trim()),
    ].join(' ');
  }
  if (overwrite || d.conclusion.trim().isEmpty) {
    d.conclusion = 'The $name served as a meaningful initiative towards fulfilling its objectives. '
        'The participation of NCC cadets demonstrated their commitment, discipline and team spirit.';
  }
  if (overwrite || d.itinerary.isEmpty) {
    d.itinerary = [
      if (rt.isNotEmpty) ItineraryRow(time: '$rt hrs', plan: 'Reporting', remarks: 'Cadets assembled at the venue and were briefed regarding the event, objectives and instructions.'),
      if (st.isNotEmpty || et.isNotEmpty)
        ItineraryRow(
          time: st.isNotEmpty && et.isNotEmpty ? '$st–$et hrs' : '${st.isNotEmpty ? st : et} hrs',
          plan: 'Conduction',
          remarks: d.activities.trim().isEmpty ? 'The $name was conducted.' : first,
        ),
      if (et.isNotEmpty) ItineraryRow(time: '$et hrs', plan: 'Conclusion', remarks: 'The event was successfully concluded.'),
    ];
  }
}

bool _hhmm(String t) => RegExp(r'^\d{4}$').hasMatch(t);

String _minutes(String from, String to) {
  final a = int.parse(from.substring(0, 2)) * 60 + int.parse(from.substring(2));
  var b = int.parse(to.substring(0, 2)) * 60 + int.parse(to.substring(2));
  if (b < a) b += 24 * 60;
  final m = b - a;
  if (m < 120) return '$m minutes';
  final h = m / 60;
  return h == h.roundToDouble() ? '${h.round()} hours' : '${h.toStringAsFixed(1)} hours';
}
