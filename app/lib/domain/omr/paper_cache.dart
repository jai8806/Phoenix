import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/test.dart';

/// The mock and its questions, kept on the phone once downloaded, so the
/// exam opens again in Airplane mode (after the app was closed, or when the
/// cadet switched to Airplane mode before opening it).
class PaperCache {
  static final _memory = <String, String>{};

  static String _key(String testId) => 'paper.$testId';

  static void save(SharedPreferences? prefs, TestDefinition t, List<Question> questions) {
    final raw = jsonEncode({
      'test': {
        'id': t.id,
        'title': t.title,
        'durationMinutes': t.durationMinutes,
        'correct': t.marking.correct,
        'wrong': t.marking.wrong,
        'questionIds': t.questionIds,
        'numbers': t.numbers,
        'omr': t.isOmr,
        'pattern': t.pattern,
        'sheetCode': t.sheetCode,
        'startedAt': t.startedAt?.toIso8601String(),
        'opensAt': t.opensAt?.toIso8601String(),
        'closesAt': t.closesAt?.toIso8601String(),
        'uploadMinutes': t.uploadMinutes,
        'setSeed': t.setSeed,
      },
      'questions': [
        for (final q in questions)
          {
            'id': q.id,
            'subject': q.subject,
            'prompt': q.prompt,
            'options': q.options,
            'correct': q.correctIndex,
            'source': q.source,
          },
      ],
    });
    _memory[_key(t.id)] = raw;
    prefs?.setString(_key(t.id), raw);
  }

  static (TestDefinition, List<Question>)? load(SharedPreferences? prefs, String testId) {
    final raw = prefs?.getString(_key(testId)) ?? _memory[_key(testId)];
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final t = m['test'] as Map<String, dynamic>;
      DateTime? time(Object? v) => v == null ? null : DateTime.parse(v as String);
      final def = TestDefinition(
        id: t['id'] as String,
        title: t['title'] as String,
        durationMinutes: (t['durationMinutes'] as num).toInt(),
        marking: MarkingScheme(correct: (t['correct'] as num).toDouble(), wrong: (t['wrong'] as num).toDouble()),
        questionIds: [for (final x in t['questionIds'] as List) x as String],
        numbers: [for (final x in t['numbers'] as List) (x as num).toInt()],
        mode: t['omr'] == true ? TestMode.omr : TestMode.app,
        pattern: t['pattern'] as String?,
        sheetCode: (t['sheetCode'] as num?)?.toInt(),
        startedAt: time(t['startedAt']),
        opensAt: time(t['opensAt']),
        closesAt: time(t['closesAt']),
        uploadMinutes: (t['uploadMinutes'] as num?)?.toInt() ?? 20,
        setSeed: (t['setSeed'] as num?)?.toInt() ?? 0,
      );
      final questions = [
        for (final x in m['questions'] as List)
          Question(
            id: (x as Map)['id'] as String,
            subject: x['subject'] as String,
            prompt: x['prompt'] as String,
            options: [for (final o in x['options'] as List) o as String],
            correctIndex: (x['correct'] as num).toInt(),
            source: x['source'] as String?,
          ),
      ];
      return (def, questions);
    } catch (_) {
      return null;
    }
  }
}
