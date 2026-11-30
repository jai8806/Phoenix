import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/exam/cert_insights.dart';
import 'package:phoenix/data/models/test.dart';
import 'package:phoenix/domain/practice.dart';
import 'package:phoenix/domain/subject_map.dart';

Question q(String id, String label) => Question(id: id, subject: label, prompt: 'Q $id', options: const ['a', 'b'], correctIndex: 0);

void main() {
  test('labels from every source map to the right subject', () {
    expect(subjectForLabel('Map Reading (MR)'), 'Map Reading'); // MCQ bank
    expect(subjectForLabel('Map Reading'), 'Map Reading'); // C Cert / B Cert papers
    expect(subjectForLabel('MR II'), 'Map Reading'); // précis chapter
    expect(subjectForLabel('Field Craft & Battle Craft'), 'Field Craft & Battle Craft');
    expect(subjectForLabel('Field Craft And Battle Craft (Fc & Bc)'), 'Field Craft & Battle Craft');
    expect(subjectForLabel('Introduction To Infantry Weapons And Equipment'), 'Infantry Weapons & Equipment');
    expect(subjectForLabel('MWE II'), 'Infantry Weapons & Equipment');
    expect(subjectForLabel('Weapon Training'), 'Weapon Training');
    expect(subjectForLabel('FD IV'), 'Drill');
    expect(subjectForLabel('AD II'), 'Drill');
    expect(subjectForLabel('PMW III'), 'Health & Hygiene');
    expect(subjectForLabel('Ncc Integration & Awareness'), 'National Integration & Awareness');
    expect(subjectForLabel('NCC II'), 'NCC General');
    expect(subjectForLabel('PMJAY'), 'Social Service & Community Development');
    expect(subjectForLabel('Mixed Subjects'), isNull);
    expect(subjectForLabel('D III'), isNull);
    expect(moreTopicForLabel('D III'), 'Drones');
    expect(moreTopicForLabel('CS II'), 'Cyber & Mobile Security');
  });

  test('every exam subject name in the mapping exists in the exam insights', () {
    final names = {for (final s in bCertInsights.subjects) s.name, for (final s in cCertInsights.subjects) s.name};
    for (final label in ['MR I', 'AF I', 'FCBC I', 'MC I', 'MWE I', 'FD I', 'WT I', 'OT I', 'NCC I', 'NI I', 'BCA I', 'DM I',
      'EA I', 'MH I', 'SSCD I', 'PDLS I', 'PMW I', 'Leadership', 'Adventure', 'Border And Coastal Areas', 'Environmental Awareness And Conservation']) {
      expect(names, contains(subjectForLabel(label)), reason: label);
    }
  });

  test('a subject pool takes MCQ bank, papers and précis; stats track done, right, mistakes', () {
    final bank = [q('1', 'Map Reading (MR)'), q('2', 'MR IV'), q('3', 'Map Reading'), q('4', 'Weapon Training'), q('5', 'D I')];
    final pool = practicePool(const PracticeScope.subject('Map Reading'), bank, bCertInsights);
    expect(pool.map((x) => x.id).toSet(), {'1', '2', '3'});
    expect(practicePool(const PracticeScope.chapter('MR IV'), bank, bCertInsights).single.id, '2');
    expect(practicePool(const PracticeScope.topic('Drones'), bank, bCertInsights).single.id, '5');

    final s = PracticeStats.of(pool, {'1': true, '2': false, '4': true});
    expect((s.total, s.done, s.right, s.wrong, s.left, s.complete), (3, 2, 1, 1, 1, false));
    expect(PracticeStats.of(pool, {'1': true, '2': true, '3': false}).complete, isTrue);
    expect(PracticeScope.parse('subject:Map Reading').key, 'subject:Map Reading');
  });

  test('sync merge: newer answer wins either way, server-only answers arrive, resets delete old server rows', () {
    final t0 = DateTime(2026, 11, 1), t1 = DateTime(2026, 11, 2), t2 = DateTime(2026, 11, 3);
    final m = mergePractice(
      local: {
        'a': PracticeAnswer(true, t2), // answered here later: wins, pushed
        'b': PracticeAnswer(false, t0), // older than the server: replaced
        'c': PracticeAnswer(true, t1), // only here: pushed
      },
      server: {
        'a': PracticeAnswer(false, t1),
        'b': PracticeAnswer(true, t1),
        'd': PracticeAnswer(true, t1), // only on the account (another device): arrives
        'e': PracticeAnswer(false, t0), // reset here at t1: deleted, not brought back
      },
      resets: {'e': t1},
    );
    expect({for (final e in m.merged.entries) e.key: e.value.correct}, {'a': true, 'b': true, 'c': true, 'd': true});
    expect(m.push.keys.toSet(), {'a', 'c'});
    expect(m.delete, {'e'});
  });
}
