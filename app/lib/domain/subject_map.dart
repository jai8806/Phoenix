/// Which exam subject a question belongs to, from its chapter label: an MCQ
/// bank or paper section ("Map Reading (MR)", "Field Craft & Battle Craft"),
/// or an Army SD/SW précis chapter code ("MR II", "PMW III", "FD IV").
library;

/// Précis (Oct 2025) chapter groups to exam subjects. Groups that are not an
/// exam subject (drones, cyber security, SDGs…) are "more topics" instead.
const _precisGroups = {
  'AF': 'Armed Forces',
  'FCBC': 'Field Craft & Battle Craft',
  'MC': 'Communication',
  'MR': 'Map Reading',
  'MWE': 'Infantry Weapons & Equipment',
  'FD': 'Drill',
  'AD': 'Drill',
  'WT': 'Weapon Training',
  'OT': 'Obstacle Training',
  'NCC': 'NCC General',
  'NI': 'National Integration & Awareness',
  'BCA': 'Border & Coastal Areas',
  'DM': 'Disaster Management',
  'EA': 'Environment Awareness',
  'MH': 'Military History',
  'SSCD': 'Social Service & Community Development',
  'PDLS': 'Personality Development',
  'ME': 'Personality Development',
  'CC': 'Personality Development',
  'PMW': 'Health & Hygiene',
};

/// Précis groups with no exam subject of their own.
const _moreTopics = {
  'D': 'Drones',
  'CS': 'Cyber & Mobile Security',
  'IC': 'Innovation & Creativity',
  'GA': 'SDGs & Adventure',
  'LWN': 'Survival in the Wild',
};

/// Section names, matched by key words (lower case, "&" read as "and").
const _keywords = [
  ('map reading', 'Map Reading'),
  ('field craft', 'Field Craft & Battle Craft'),
  ('military history', 'Military History'),
  ('infantry weapons', 'Infantry Weapons & Equipment'),
  ('weapon training', 'Weapon Training'),
  ('armed forces', 'Armed Forces'),
  ('communication', 'Communication'),
  ('personality', 'Personality Development'),
  ('leadership', 'Leadership'),
  ('social service', 'Social Service & Community Development'),
  ('sscd', 'Social Service & Community Development'),
  ('pmjay', 'Social Service & Community Development'),
  ('health', 'Health & Hygiene'),
  ('national integration', 'National Integration & Awareness'),
  ('ncc integration', 'National Integration & Awareness'),
  ('disaster', 'Disaster Management'),
  ('adventure', 'Adventure'),
  ('border', 'Border & Coastal Areas'),
  ('ncc general', 'NCC General'),
  ('obstacle', 'Obstacle Training'),
  ('environment', 'Environment Awareness'),
  ('drill', 'Drill'),
];

final _code = RegExp(r'^([A-Z]{1,5})\s+[IVX]+$');

/// The précis group of a chapter code ("MR II" -> "MR"), or null.
String? precisGroup(String label) => _code.firstMatch(label.trim())?.group(1);

/// The exam subject (as named in the exam insights) for a question label, or
/// null for mixed / general questions and topics outside the exam subjects.
String? subjectForLabel(String label) {
  final g = precisGroup(label);
  if (g != null) return _precisGroups[g];
  final l = label.toLowerCase().replaceAll('&', 'and');
  for (final (k, s) in _keywords) {
    if (l.contains(k)) return s;
  }
  return null;
}

/// A précis topic outside the exam subjects ("Drones"), or null.
String? moreTopicForLabel(String label) {
  final g = precisGroup(label);
  return g == null ? null : _moreTopics[g];
}

/// All "more topics" names, in a fixed order.
List<String> get moreTopicNames => _moreTopics.values.toList();
