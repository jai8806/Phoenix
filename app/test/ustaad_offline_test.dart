import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/models/test.dart';
import 'package:phoenix/domain/bank_answers.dart';
import 'package:phoenix/domain/quick_facts.dart';

Question q(String id, String prompt, List<String> options, int i) =>
    Question(id: id, subject: 'X', prompt: prompt, options: options, correctIndex: i);

void main() {
  test('the head of NCC at a college is the ANO; the head of NCC is the DG', () {
    expect(quickFactFor('who is the head of ncc at college level')?.id, 'ncc_levels');
    expect(quickFactFor('who heads the ncc company in our college')?.id, 'ncc_levels');
    expect(quickFactFor('who commands an ncc battalion')?.id, 'ncc_levels');
    expect(quickFactFor('who is the head of ncc')?.id, 'dg_ncc');
    expect(quickFactFor('who is the current dg ncc')?.id, 'dg_ncc');
  });

  final bank = BankIndex([
    q('1', 'How many Directorates are there in the NCC?', ['15', '17'], 1),
    q('2', 'The full form of ANO is __________', ['Associate NCC Officer', 'Army NCC Officer'], 0),
    q('3', 'Which of the following is NOT a gallantry award?', ['Param Vir Chakra', 'Padma Shri'], 1),
    q('4', 'Which of these are field signals?', ['Advance', 'All of the above'], 1),
    for (var i = 0; i < 20; i++) q('f$i', 'Filler question number $i about topic$i', ['a', 'b'], 0),
  ]);

  test('a close bank question answers directly; NCC shorthand is spelt out', () {
    final m = bank.search('how many directorates in ncc').first;
    expect((m.strong, m.answer), (true, '17'));
    expect(bank.search('full form of ANO').first.answer, 'Associate NCC Officer');
  });

  test('NOT questions and option-relative answers are not used as facts', () {
    expect(bank.search('gallantry award param vir chakra'), isEmpty);
    expect(bank.search('field signals'), isEmpty);
    expect(bank.search('which is not a gallantry award').first.answer, 'Padma Shri');
  });

  test('unrelated questions find nothing', () {
    expect(bank.search('who won the cricket world cup'), isEmpty);
  });
}
