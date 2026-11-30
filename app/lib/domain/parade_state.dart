import 'package:intl/intl.dart';

import '../data/models/cadet_record.dart';

/// A cadet's attendance at a parade or event.
enum Mark {
  present('P'),
  absent('A'),

  /// Away at a camp: counted as present, shown as "+1".
  camp('Camp'),

  /// Absent with permission: listed, but not counted against the cadet.
  excused('Ex');

  const Mark(this.short);
  final String short;
}

/// One year-and-wing cell: on the ground, in camp, absent, excused.
class StateCell {
  int ground = 0, camp = 0, absent = 0, excused = 0;
  int get present => ground + camp;
  int get strength => present + absent + excused;
  void add(StateCell o) {
    ground += o.ground;
    camp += o.camp;
    absent += o.absent;
    excused += o.excused;
  }

  /// "09+1" when someone is in camp, as on the paper parade state.
  String presentText() => camp > 0 ? '${_n(ground)}+$camp' : _n(ground);
}

String _n(int v) => v.toString().padLeft(2, '0');

/// The parade state: years I, II, III by SD / SW.
class ParadeState {
  ParadeState(this.cells, this.names);

  /// [year][wing]: year 1..3, wing 'SD' / 'SW'.
  final Map<int, Map<String, StateCell>> cells;

  /// Names by mark, for the lists under the table.
  final Map<Mark, List<CadetRecord>> names;

  StateCell row(int year) => StateCell()
    ..add(cells[year]!['SD']!)
    ..add(cells[year]!['SW']!);
  StateCell wing(String w) {
    final c = StateCell();
    for (final y in cells.keys) {
      c.add(cells[y]![w]!);
    }
    return c;
  }

  StateCell get total => StateCell()
    ..add(wing('SD'))
    ..add(wing('SW'));
  int get strength => total.strength;
}

/// Unmarked cadets count as absent.
ParadeState paradeState(List<CadetRecord> cadets, Map<String, Mark> marks, DateTime on) {
  final cells = {for (final y in [1, 2, 3]) y: {'SD': StateCell(), 'SW': StateCell()}};
  final names = {for (final m in Mark.values) m: <CadetRecord>[]};
  for (final c in cadets) {
    final y = c.nccYear(on).clamp(1, 3);
    final cell = cells[y]![c.wing == 'SW' ? 'SW' : 'SD']!;
    final m = marks[c.id] ?? Mark.absent;
    switch (m) {
      case Mark.present:
        cell.ground++;
      case Mark.camp:
        cell.camp++;
      case Mark.absent:
        cell.absent++;
      case Mark.excused:
        cell.excused++;
    }
    names[m]!.add(c);
  }
  return ParadeState(cells, names);
}

/// "2026-2027": the NCC training year (starting in July) for [on].
String trainingYear(DateTime on) {
  final start = on.month >= 7 ? on.year : on.year - 1;
  return '$start-${start + 1}';
}

enum StateStyle {
  /// Line by line, as seniors already send it on WhatsApp. The default.
  message,

  /// A table like the paper parade state form.
  table,
}

String _yearName(int y) => const {1: '1st Years', 2: '2nd Years', 3: '3rd Years'}[y]!;

/// The parade state as a WhatsApp message.
String paradeStateText(
  ParadeState s, {
  required String institute,
  required DateTime date,
  String? paradeNo,
  String? time,
  String? occasion,
  bool withNames = true,
  StateStyle style = StateStyle.message,
  String heading = 'Parade state',
  String? forWhom,
}) {
  final body = style == StateStyle.table
      ? _tableText(s, institute: institute, date: date, paradeNo: paradeNo, time: time, occasion: occasion, heading: heading, forWhom: forWhom)
      : _messageText(s, institute: institute, date: date, paradeNo: paradeNo, time: time, occasion: occasion, heading: heading, forWhom: forWhom);
  return withNames ? '$body${_namesText(s, date)}' : body;
}

String _messageText(ParadeState s,
    {required String institute, required DateTime date, String? paradeNo, String? time, String? occasion,
    String heading = 'Parade state', String? forWhom}) {
  String part(String wing, StateCell c) {
    final present = c.camp > 0 ? '${_n(c.ground)} present + ${c.camp} in camp' : '${_n(c.ground)} present';
    return '$wing: $present, ${_n(c.absent)} absent${c.excused > 0 ? ', ${c.excused} excused' : ''}';
  }

  final t = s.total;
  final head = [
    if (paradeNo != null && paradeNo.trim().isNotEmpty) 'Parade No ${paradeNo.trim()}',
    DateFormat('EEE dd/MM/yyyy').format(date),
    if (time != null && time.trim().isNotEmpty) time.trim(),
  ].join(' · ');
  final b = StringBuffer()
    ..writeln('Jai Hind')
    ..writeln('*$heading · $institute*')
    ..writeln(head);
  if (forWhom != null && forWhom.trim().isNotEmpty) b.writeln('For: ${forWhom.trim()}');
  if (occasion != null && occasion.trim().isNotEmpty) b.writeln('Event: ${occasion.trim()}');
  for (final y in [1, 2, 3]) {
    final r = s.row(y);
    if (r.strength == 0) continue;
    b
      ..writeln()
      ..writeln('*${_yearName(y)}* (strength ${r.strength})')
      ..writeln(part('SDs', s.cells[y]!['SD']!))
      ..writeln(part('SWs', s.cells[y]!['SW']!))
      ..writeln('Present: ${r.present} of ${r.strength}');
  }
  final sd = s.wing('SD'), sw = s.wing('SW');
  b
    ..writeln()
    ..writeln('*Overall*')
    ..writeln('SDs present: ${sd.present} of ${sd.strength}${sd.camp > 0 ? ' (${sd.camp} in camp)' : ''}')
    ..writeln('SWs present: ${sw.present} of ${sw.strength}${sw.camp > 0 ? ' (${sw.camp} in camp)' : ''}')
    ..writeln('On ground: ${t.ground}')
    ..writeln('In camp: ${t.camp}')
    ..writeln('*Total present: ${t.present} of ${s.strength}*')
    ..write('*Absent: ${t.absent}*${t.excused > 0 ? '\n*Excused: ${t.excused}*' : ''}');
  return b.toString();
}

String _namesText(ParadeState s, DateTime date) {
  String who(CadetRecord c) => '${c.rank == 'CDT' ? '' : '${c.rank} '}${c.name}';
  final b = StringBuffer();
  void list(String head, List<CadetRecord> cs) {
    if (cs.isEmpty) return;
    b
      ..writeln()
      ..writeln()
      ..write('*$head (${cs.length})*');
    for (final y in [1, 2, 3]) {
      for (final w in ['SD', 'SW']) {
        final group = [for (final c in cs) if (c.nccYear(date).clamp(1, 3) == y && c.wing == w) c];
        if (group.isEmpty) continue;
        b
          ..writeln()
          ..write('${_yearName(y).replaceAll('Years', 'yr')} ${w}s: ${group.map(who).join(', ')}');
      }
    }
  }

  list('Absent', s.names[Mark.absent]!);
  list('Excused', s.names[Mark.excused]!);
  list('In camp', s.names[Mark.camp]!);
  return b.toString();
}

String _tableText(ParadeState s,
    {required String institute, required DateTime date, String? paradeNo, String? time, String? occasion,
    String heading = 'Parade state', String? forWhom}) {
  const roman = {1: 'I', 2: 'II', 3: 'III'};
  String cell(StateCell c) => '${c.presentText().padRight(4)} ${_n(c.absent)}';
  String line(String yr, StateCell sd, StateCell sw, StateCell tot) =>
      '${yr.padRight(3)} | ${cell(sd)} | ${cell(sw)} | ${tot.present.toString().padLeft(2, '0').padRight(3)} ${_n(tot.absent)}';
  const rule = '----+---------+---------+-------';
  final t = s.total;
  final b = StringBuffer()
    ..writeln('*INSTITUTIONAL TRAINING PARADE STATUS*')
    ..writeln('*TRG YEAR ${trainingYear(date)}*')
    ..writeln()
    ..writeln('Institute: $institute');
  if (heading != 'Parade state') b.writeln('Session: $heading');
  if (forWhom != null && forWhom.trim().isNotEmpty) b.writeln('For: ${forWhom.trim()}');
  if (occasion != null && occasion.trim().isNotEmpty) b.writeln('Event: ${occasion.trim()}');
  if (paradeNo != null && paradeNo.trim().isNotEmpty) b.writeln('Parade No: ${paradeNo.trim()}');
  b.writeln('Date: ${DateFormat('dd/MM/yyyy').format(date)}');
  if (time != null && time.trim().isNotEmpty) b.writeln('Time: ${time.trim()}');
  b
    ..writeln()
    ..writeln('```')
    ..writeln('Yr  | SD      | SW      | Total')
    ..writeln('    | P    A  | P    A  | P   A')
    ..writeln(rule);
  for (final y in [1, 2, 3]) {
    b.writeln(line(roman[y]!, s.cells[y]!['SD']!, s.cells[y]!['SW']!, s.row(y)));
  }
  b
    ..writeln(rule)
    ..writeln(line('Tot', s.wing('SD'), s.wing('SW'), t))
    ..writeln('```')
    ..writeln()
    ..writeln('On ground : ${_n(t.ground)}')
    ..writeln('In camp   : ${_n(t.camp)}')
    ..writeln('*Present  : ${_n(t.present)}*')
    ..writeln('*Absent   : ${_n(t.absent)}*')
    ..write('${t.excused > 0 ? 'Excused   : ${_n(t.excused)}\n' : ''}Strength  : ${_n(s.strength)}');
  return b.toString();
}
