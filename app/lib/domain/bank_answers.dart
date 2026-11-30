import 'dart:math';

import '../data/models/test.dart';
import 'precis_search.dart';

/// A question-bank or past-paper question that matches what a cadet asked,
/// with its answer: the bank's 3,000+ answered questions as offline facts.
class BankMatch {
  const BankMatch(this.question, this.score, this.coverage, this.matched);

  final Question question;
  final double score;

  /// Share of the asked question's meaning (by word weight) found in this one.
  final double coverage;

  /// How many of the asked question's words it contains.
  final int matched;

  String get answer => question.options[question.correctIndex];

  /// Close enough to answer with directly.
  bool get strong => (coverage >= 0.8 && matched >= 2) || (coverage >= 0.6 && matched >= 4);
}

/// Answers that only make sense next to their options.
final _relative = RegExp(r'^(all|none|both|either|neither)\b|\b(of (the )?(above|these))\b|^\(?[a-d]\)?( and \(?[a-d]\)?)?$',
    caseSensitive: false);
final _negative = RegExp(r'\b(not|except|incorrect|false|wrong)\b', caseSensitive: false);

/// Words too common in the bank to tell questions apart.
const _generic = {
  'ncc', 'cadet', 'following', 'called', 'known', 'correct', 'option', 'statement', 'india', 'indian',
  'many', 'much', 'number', 'total', 'present', 'current', 'currently', 'name', 'type',
};

class BankIndex {
  BankIndex(List<Question> questions) {
    for (final q in questions) {
      if (q.correctIndex >= q.options.length) continue;
      final a = q.options[q.correctIndex].trim();
      if (_relative.hasMatch(a)) continue;
      final tokens = [...tokenize(q.prompt), ...tokenize(a)];
      if (tokens.isEmpty) continue;
      _questions.add(q);
      final tf = <String, int>{};
      for (final t in tokens) {
        tf[t] = (tf[t] ?? 0) + 1;
      }
      _tf.add(tf);
      _len.add(tokens.length);
      for (final t in tf.keys) {
        _df[t] = (_df[t] ?? 0) + 1;
      }
    }
    _avg = _len.isEmpty ? 1 : _len.reduce((a, b) => a + b) / _len.length;
  }

  final _questions = <Question>[];
  final _tf = <Map<String, int>>[];
  final _len = <int>[];
  final _df = <String, int>{};
  late final double _avg;

  int get size => _questions.length;

  double _idf(String t) {
    final n = _questions.length;
    final df = _df[t] ?? 0;
    final idf = log(1 + (n - df + 0.5) / (df + 0.5));
    return _generic.contains(t) ? idf * 0.3 : idf;
  }

  /// The asked question's words, with NCC shorthand spelt out ("ANO" ->
  /// "associate ncc officer").
  static List<String> termsOf(String question) {
    final lower = ' ${question.toLowerCase()} ';
    final extra = [
      for (final e in synonyms.entries)
        if (lower.contains(' ${e.key} ') || lower.contains(' ${e.key}?')) e.value,
    ];
    return {...tokenize(question), ...tokenize(extra.join(' '))}.toList();
  }

  /// Best matches, strongest first.
  List<BankMatch> search(String question, {int k = 3}) {
    final terms = termsOf(question);
    if (terms.isEmpty || _questions.isEmpty) return const [];
    final asksNegative = _negative.hasMatch(question);
    final total = terms.fold(0.0, (a, t) => a + _idf(t));
    final out = <BankMatch>[];
    for (var i = 0; i < _questions.length; i++) {
      final tf = _tf[i];
      var s = 0.0, covered = 0.0;
      var matched = 0;
      for (final t in terms) {
        final f = tf[t];
        if (f == null) continue;
        matched++;
        covered += _idf(t);
        s += _idf(t) * f * 2.2 / (f + 1.2 * (0.25 + 0.75 * _len[i] / _avg));
      }
      if (matched == 0) continue;
      final coverage = covered / total;
      if (coverage < 0.5) continue;
      if (!asksNegative && _negative.hasMatch(_questions[i].prompt)) continue;
      out.add(BankMatch(_questions[i], s * coverage, coverage, matched));
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    // The same question often appears in several banks and papers.
    final seen = <String>{};
    return [
      for (final m in out)
        if (seen.add('${m.question.prompt.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}|${m.answer.toLowerCase()}')) m,
    ].take(k).toList();
  }
}
