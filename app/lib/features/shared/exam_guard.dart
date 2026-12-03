import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/test_env.dart';
import '../../core/theme/tokens.dart';
import '../../data/providers.dart';

/// What the phone can do to keep an exam honest.
abstract class ExamSecurity {
  /// Can tell whether the phone is offline (the Android app).
  bool get checksOnline;

  /// Blocks screenshots, recordings and Circle to Search (the Android app).
  bool get blocksCapture;

  /// Secure screen and screen pinning on or off.
  Future<void> lock(bool on);

  /// True online, false offline, null when it can't tell.
  Future<bool?> isOnline();
}

/// The Android app: FLAG_SECURE, screen pinning and a network check, through
/// MainActivity's "phoenix/exam" channel.
class AndroidExamSecurity implements ExamSecurity {
  const AndroidExamSecurity();

  static const _channel = MethodChannel('phoenix/exam');

  @override
  bool get checksOnline => true;

  @override
  bool get blocksCapture => true;

  @override
  Future<void> lock(bool on) async {
    try {
      await _channel.invokeMethod<bool>('secure', on);
      await _channel.invokeMethod<bool>('pin', on);
    } catch (_) {
      // Never stop an exam because the phone refused.
    }
  }

  @override
  Future<bool?> isOnline() async {
    try {
      return await _channel.invokeMethod<bool>('online');
    } catch (_) {
      return null;
    }
  }
}

/// The website (iPhones, laptops): nothing to lock; the paper is hidden
/// whenever the cadet switches away, and that is counted.
class BasicExamSecurity implements ExamSecurity {
  const BasicExamSecurity();

  @override
  bool get checksOnline => false;

  @override
  bool get blocksCapture => false;

  @override
  Future<void> lock(bool on) async {}

  @override
  Future<bool?> isOnline() async => null;
}

/// The Android app locks down; the website and widget tests get the basic guard
/// (tests that want the Android behaviour override this).
final examSecurityProvider = Provider<ExamSecurity>((ref) =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !runningUnderFlutterTest
        ? const AndroidExamSecurity()
        : const BasicExamSecurity());

/// One cadet's sitting of one exam, kept on the phone so closing and
/// reopening the app neither resets the clock nor wipes the record.
class ExamSession extends ChangeNotifier {
  ExamSession._(this._prefs, this._key, Map<String, dynamic> m)
      : startedAt = m['startedAt'] == null ? null : DateTime.tryParse(m['startedAt'] as String),
        leftApp = (m['leftApp'] as num?)?.toInt() ?? 0,
        wentOnline = (m['wentOnline'] as num?)?.toInt() ?? 0,
        finished = m['finished'] == true,
        answers = {for (final e in ((m['answers'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt()},
        reopened = m['startedAt'] != null {
    // Coming back to an exam already under way counts as leaving the app.
    if (reopened && !finished) {
      leftApp++;
      _save();
    }
  }

  static final _memory = <String, String>{};

  factory ExamSession.load(SharedPreferences? prefs, {required String userId, required String testId}) {
    final key = 'exam.$userId.$testId';
    final raw = prefs?.getString(key) ?? _memory[key];
    Map<String, dynamic> m = const {};
    if (raw != null) {
      try {
        m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    return ExamSession._(prefs, key, m);
  }

  final SharedPreferences? _prefs;
  final String _key;

  /// When the paper was first shown; null before that.
  DateTime? startedAt;
  int leftApp;
  int wentOnline;

  /// Pressed Finish: the paper never opens again, even after reopening the app.
  bool finished;

  /// In-app tests: question id -> chosen option.
  final Map<String, int> answers;

  /// The app was closed and opened again during this exam.
  final bool reopened;

  void start(DateTime now) {
    if (startedAt != null) return;
    startedAt = now;
    _save();
  }

  void finish() {
    if (finished) return;
    finished = true;
    _save();
  }

  void countLeftApp() {
    leftApp++;
    _save();
  }

  void countWentOnline() {
    wentOnline++;
    _save();
  }

  void setAnswer(String questionId, int? option) {
    option == null ? answers.remove(questionId) : answers[questionId] = option;
    _save();
  }

  /// Submitted: nothing left to keep.
  void clear() {
    _prefs?.remove(_key);
    _memory.remove(_key);
  }

  void _save() {
    final raw = jsonEncode({
      'startedAt': startedAt?.toIso8601String(),
      'leftApp': leftApp,
      'wentOnline': wentOnline,
      'finished': finished,
      'answers': answers,
    });
    _prefs?.setString(_key, raw);
    _memory[_key] = raw;
    notifyListeners();
  }
}

/// Shows [child] (the question paper) only while the exam is being sat
/// honestly. On the Android app: secure screen, pinned, and only while the
/// phone is offline. Everywhere: hidden while the cadet is away from the app.
class ExamGuard extends ConsumerStatefulWidget {
  const ExamGuard({
    super.key,
    required this.session,
    required this.child,
    this.active = true,
    this.what = 'the paper',
    this.timerRunning = false,
  });

  final ExamSession session;
  final Widget child;

  /// False once the paper is finished: the lock comes off.
  final bool active;

  /// "the paper" / "your sheet", for the messages.
  final String what;

  /// The clock runs while the cadet goes offline (an OMR mock the ANO started).
  final bool timerRunning;

  @override
  ConsumerState<ExamGuard> createState() => _ExamGuardState();
}

class _ExamGuardState extends ConsumerState<ExamGuard> with WidgetsBindingObserver {
  Timer? _poll;
  bool? _online; // null until the first check
  bool _away = false;
  bool _leftCounted = false; // this time away is already counted
  bool _locked = false;
  bool _checking = false;

  // Kept from the start: the lock must come off in dispose, when ref can't be used.
  late final ExamSecurity _security = ref.read(examSecurityProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _activate();
  }

  @override
  void didUpdateWidget(ExamGuard old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _activate();
    if (!widget.active && old.active) _deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deactivate();
    super.dispose();
  }

  void _activate() {
    if (!_locked) {
      _locked = true;
      _security.lock(true);
    }
    _check();
    _poll ??= Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  void _deactivate() {
    _poll?.cancel();
    _poll = null;
    if (_locked) {
      _locked = false;
      _security.lock(false);
    }
  }

  Future<void> _check() async {
    if (_checking || !mounted || !widget.active) return;
    if (!_security.checksOnline) {
      if (_online != false) setState(() => _online = false);
      if (!_away) widget.session.start(ref.read(clockProvider)());
      return;
    }
    _checking = true;
    final online = await _security.isOnline();
    _checking = false;
    if (!mounted || !widget.active) return;
    final now = online == true;
    if (now && _online == false && widget.session.startedAt != null) widget.session.countWentOnline();
    if (!now && !_away) widget.session.start(ref.read(clockProvider)());
    if (_online != now) setState(() => _online = now);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.active) return;
    final away = state != AppLifecycleState.resumed;
    // Pulling down the notification shade only makes the app inactive; leaving
    // it (home, recent apps, another tab) pauses or hides it.
    if (!_leftCounted && (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) &&
        widget.session.startedAt != null) {
      _leftCounted = true;
      widget.session.countLeftApp();
    }
    if (!away) _leftCounted = false;
    if (away != _away) setState(() => _away = away);
    if (!away) _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    final security = _security;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;

    Widget cover({required IconData icon, required String title, required String message, Color? tone, Widget? extra}) =>
        ColoredBox(
          color: c.surface,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 56, color: tone ?? c.primary),
                  const SizedBox(height: Space.md),
                  Text(title, style: t.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: Space.sm),
                  Text(message, style: t.bodyLarge, textAlign: TextAlign.center),
                  if (extra != null) ...[const SizedBox(height: Space.lg), extra],
                ]),
              ),
            ),
          ),
        );

    if (_away) {
      return cover(
        icon: Icons.visibility_off_outlined,
        title: '${_cap(widget.what)} is hidden',
        message: 'Come back to Phoenix to continue. Leaving the exam is recorded and shown to your CSUO / SUO.',
        tone: c.error,
      );
    }
    if (security.checksOnline && _online != false) {
      if (_online == null) return ColoredBox(color: c.surface); // checking, for a moment
      final started = widget.session.startedAt != null;
      return cover(
        icon: Icons.airplanemode_active,
        title: started ? 'You are online' : 'Turn on Airplane mode',
        message: started
            ? '${_cap(widget.what)} is hidden until the phone is offline again. Turn Airplane mode back on, with Wi-Fi off. '
                'Going online during the exam is recorded and shown to your CSUO / SUO.'
            : 'Paper downloaded. Turn on Airplane mode and keep Wi-Fi and Bluetooth off. '
                '${_cap(widget.what)} opens as soon as the phone is offline.'
                '${widget.timerRunning ? ' The timer is already running.' : ' Your time starts then.'}',
        tone: started ? c.error : null,
        extra: Text(
          'Screenshots, screen recording and Circle to Search are blocked during the exam. '
          'Internet comes back when you finish.',
          style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      );
    }
    return widget.child;
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
