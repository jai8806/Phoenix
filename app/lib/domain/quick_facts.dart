import 'bank_answers.dart';
import 'precis_search.dart';

/// A short, checked answer for questions the précis answers badly or not at
/// all: facts that change (who holds an appointment) and ones scattered
/// across chapters. Each names its source and when it was last checked.
class QuickFact {
  const QuickFact({
    required this.id,
    required this.triggers,
    required this.answer,
    required this.source,
    this.checked,
    this.exclude = const [],
  });

  final String id;

  /// The fact applies when every word of any one group is in the question
  /// (words are stemmed the way the précis search stems them).
  final List<List<String>> triggers;

  /// Questions containing any of these words are about something else.
  final List<String> exclude;

  /// Plain text; lines starting with "- " are shown as bullets, **bold** as bold.
  final String answer;
  final String source;

  /// When a fact that can change was last checked, e.g. "Nov 2026".
  final String? checked;

  bool matches(Set<String> words) =>
      !exclude.any((e) => words.contains(stem(e))) &&
      triggers.any((group) => group.every((w) => words.contains(stem(w))));
}

/// Update these when appointments change; they win over the précis.
const quickFacts = <QuickFact>[
  QuickFact(
    id: 'ncc_levels',
    triggers: [
      ['head', 'college'], ['head', 'institution'], ['head', 'institute'], ['head', 'school'], ['head', 'university'],
      ['charge', 'college'], ['incharge', 'college'], ['lead', 'college'], ['command', 'college'], ['officer', 'college'],
      ['head', 'company'], ['command', 'company'], ['head', 'battalion'], ['command', 'battalion'], ['head', 'unit'],
      ['command', 'unit'], ['head', 'group'], ['command', 'group'], ['head', 'directorate'], ['command', 'directorate'],
      ['hierarchy', 'ncc'], ['levels', 'ncc'], ['chain', 'command', 'ncc'],
    ],
    exclude: ['crest', 'flag', 'song', 'motto'],
    answer: 'At the **college (institution) level**, NCC is led by the **Associate NCC Officer (ANO)**: a teacher of the college '
        'commissioned in the NCC as a **Lieutenant, Captain or Major**, who commands the company there.\n'
        '- **Battalion / unit**: commanded by a **Colonel or Lieutenant Colonel** (the CO).\n'
        '- **Group HQ**: 5–7 units under a **Group Commander** (Brigadier / Colonel).\n'
        '- **Directorate** (state level): under an **ADG / DDG**.\n'
        '- **HQ DG NCC**, New Delhi: the **Director General (DG NCC)** heads the whole Corps.',
    source: 'NB & CP SD/SW (Oct 2025) · NCC I · p. 5',
  ),
  QuickFact(
    id: 'dg_ncc',
    triggers: [
      ['dg', 'ncc'],
      ['director', 'general', 'ncc'],
      ['head', 'ncc'],
      ['chief', 'ncc'],
      ['heads', 'ncc'],
      ['current', 'dg'],
    ],
    exclude: ['commendation', 'card', 'insignia', 'badge', 'additional', 'deputy', 'adg', 'ddg', 'directorate',
      'college', 'institution', 'institute', 'school', 'university', 'company', 'battalion', 'unit', 'group', 'level', 'levels',
      'state', 'hierarchy'],
    answer: '**Lt Gen Virendra Vats**, YSM, SM, VSM, is the **Director General of the NCC (DG NCC)**, the head of the Corps.\n'
        '- He took over on **1 October 2025** from Lt Gen Gurbirpal Singh.\n'
        '- The DG NCC heads **HQ DG NCC in New Delhi** and is an officer of the rank of **Lieutenant General** '
        '(or equivalent from the Navy or Air Force).\n'
        '- Under him: Additional DGs, then **17 Directorates** (each under an ADG/DDG), then Group HQs and units.',
    source: 'HQ DG NCC · organisation from NB & CP SD/SW (Oct 2025) · NCC I · p. 5',
    checked: 'Nov 2026',
  ),
  QuickFact(
    id: 'cadet_ranks',
    triggers: [
      ['rank', 'cadet'],
      ['ranks', 'ncc'],
      ['rank', 'ncc'],
      ['appointment', 'cadet'],
      ['appointments', 'ncc'],
      ['highest', 'cadet'],
      ['senior', 'most', 'cadet'],
      ['csuo'],
      ['juo'],
      ['suo'],
      ['under', 'officer'],
    ],
    exclude: ['ano', 'army', 'navy', 'air', 'badge', 'jco', 'nco', 'dg', 'director', 'instructor', 'uoi', 'commissioned', 'lieutenant', 'captain', 'major'],
    answer: 'Cadet ranks (appointments) in a Senior Division / Senior Wing company, **highest first**:\n'
        '- **CSUO**, Company Senior Under Officer (often called **SUO**): the senior-most cadet, the link between cadets and the ANO.\n'
        '- **JUO**, Junior Under Officer: assists and understudies the CSUO.\n'
        '- **CSM**, Company Sergeant Major: controls the company and keeps the parade state.\n'
        '- **CQMS**, Company Quarter Master Sergeant: helps the ANO issue and receive stores.\n'
        '- **Sergeant**: controls a platoon.\n'
        '- **Corporal**: controls a section.\n'
        '- **Lance Corporal**: assists the corporal.\n'
        'So the **highest rank a cadet can hold is CSUO / SUO**.',
    source: 'Common Subject SD/SW · N-5 · Cadet Appointments · p. 33–34',
  ),
  QuickFact(
    id: 'ncc_day',
    triggers: [
      ['ncc', 'day'],
    ],
    exclude: ['army', 'navy', 'republic', 'independence', 'routine', 'camp'],
    answer: '**NCC Day** is celebrated on the **fourth Sunday of November** every year.\n'
        '- In 2026 it fell on **22 November**; in 2027 it falls on **28 November**.\n'
        '- It marks the raising of the NCC in 1948.',
    source: 'NCC calendar',
  ),
  QuickFact(
    id: 'ncc_raised',
    triggers: [
      ['ncc', 'raised'],
      ['ncc', 'formed'],
      ['ncc', 'established'],
      ['ncc', 'founded'],
      ['ncc', 'started'],
      ['ncc', 'existence'],
      ['ncc', 'act'],
      ['ncc', 'year'],
    ],
    exclude: ['day'],
    answer: 'The NCC formally came into existence on **15 July 1948** through the **NCC Act (Act XXXI of 1948)** of Parliament.\n'
        '- Girls Division: raised July 1949.\n'
        '- Air Wing: 1 April 1950.\n'
        '- Naval Wing: July 1952, so all three services were represented.',
    source: 'Common Subject SD/SW · N-1 · Introduction · p. 3',
  ),
  QuickFact(
    id: 'ncc_motto',
    triggers: [
      ['motto', 'ncc'],
      ['ncc', 'motto'],
    ],
    answer: 'The motto of the NCC is **"Unity and Discipline"** (*Ekta aur Anushasan*).',
    source: 'Common Subject SD/SW · N-1 · p. 3',
  ),
];

QuickFact? quickFactFor(String question) {
  final words = rawWords(question).map(stem).toSet();
  for (final f in quickFacts) {
    if (f.matches(words)) return f;
  }
  return null;
}

/// What Ustaad shows for a question: a checked quick fact when one applies,
/// a matching answered question from the banks and past papers, and the
/// précis' own words, with how sure Ustaad is.
class UstaadAnswer {
  const UstaadAnswer({this.fact, this.bank, required this.precis});
  final QuickFact? fact;

  /// A bank / past-paper question that asks the same thing, with its answer.
  final BankMatch? bank;
  final PrecisAnswer precis;

  bool get found => fact != null || bank != null || precis.found;

  /// 0-1. A checked fact or a strong bank match is sure; otherwise the
  /// précis lines' own confidence.
  double get confidence => fact != null ? 1 : (bank != null ? 0.9 : precis.confidence);

  /// Sure enough to answer offline without asking the AI.
  bool get confident => confidence >= 0.65;

  /// Everything shown, as plain text (for tests and the AI prompt).
  String get displayText => [
        if (fact != null) fact!.answer.replaceAll('**', '').replaceAll('*', ''),
        if (bank != null) 'Q: ${bank!.question.prompt} A: ${bank!.answer}',
        for (final s in precis.snippets) s.text,
      ].join('\n');

  /// Evidence for the AI to check against: the fact and the bank answers.
  List<String> evidence(List<BankMatch> matches) => [
        if (fact != null) fact!.answer.replaceAll('**', ''),
        for (final m in matches.take(3)) 'Question bank / past paper: "${m.question.prompt}" Answer: ${m.answer}',
      ];

  String get source => fact?.source ?? (precis.snippets.isEmpty ? '' : precis.snippets.first.passage.citation);
}

UstaadAnswer askUstaad(String question, PrecisSearch search, {BankIndex? bank, bool preferSenior = true}) {
  final fact = quickFactFor(question);
  final matches = bank?.search(question, k: 1) ?? const <BankMatch>[];
  final strong = matches.isNotEmpty && matches.first.strong ? matches.first : null;
  final precis = search.answer(question, preferSenior: preferSenior, maxSnippets: fact == null && strong == null ? 3 : 2);
  return UstaadAnswer(fact: fact, bank: fact == null ? strong : null, precis: precis);
}
