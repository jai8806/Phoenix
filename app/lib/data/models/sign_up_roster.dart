import 'user.dart';

/// A name on the unit's nominal roll that a new account can pick.
class RosterChoice {
  const RosterChoice({
    required this.id,
    required this.fullName,
    this.division,
    this.trainingYear,
    this.rank,
    this.appointment,
  });

  final String id;
  final String fullName;
  final Division? division;
  final int? trainingYear;
  final String? rank;
  final Appointment? appointment;

  /// 3rd years without an appointment pick their own rank.
  bool get picksRank => trainingYear == 3 && rank == null;

  /// "SD · 3rd year".
  String get subtitle => [
        if (division != null) division!.name.toUpperCase(),
        if (trainingYear != null) '${ordinalYear(trainingYear!)} year',
      ].join(' · ');
}

/// Ranks a 3rd year without an appointment can choose.
const thirdYearRanks = ['SGT', 'CPL', 'LCPL', 'CDT'];

String ordinalYear(int y) => switch (y) { 1 => '1st', 2 => '2nd', 3 => '3rd', _ => '${y}th' };

RosterChoice rosterChoiceFromRow(Map<String, dynamic> r) => RosterChoice(
      id: r['id'] as String,
      fullName: r['full_name'] as String,
      division: enumByName(Division.values, r['division'] as String?),
      trainingYear: (r['training_year'] as num?)?.toInt(),
      rank: r['rank'] as String?,
      appointment: enumByName(Appointment.values, r['appointment'] as String?),
    );

/// Names matching [query] (any word, any order), grouped by year, seniors first.
List<(int?, List<RosterChoice>)> groupChoices(List<RosterChoice> all, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final shown = all.where((c) {
    final n = c.fullName.toLowerCase();
    return words.every(n.contains);
  }).toList()
    ..sort((a, b) {
      final y = (b.trainingYear ?? 0).compareTo(a.trainingYear ?? 0);
      return y != 0 ? y : a.fullName.compareTo(b.fullName);
    });
  final groups = <(int?, List<RosterChoice>)>[];
  for (final c in shown) {
    if (groups.isEmpty || groups.last.$1 != c.trainingYear) groups.add((c.trainingYear, []));
    groups.last.$2.add(c);
  }
  return groups;
}
