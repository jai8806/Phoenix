import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'demo/demo_data.dart';
import 'models/user.dart';

/// Where the confirmation email sends people: opens the app, which finishes
/// signing them in. Must be listed in Supabase → Authentication → URL
/// Configuration → Redirect URLs.
const authRedirectUrl = 'app.phoenixcadet.phoenix://login-callback';

/// What to tell a cadet when signing in fails, by Supabase Auth error code.
String signInMessage(String? code, String message) => switch (code) {
      'email_not_confirmed' => 'Confirm your email address first: open the link we sent you, then sign in. '
          'No email? Ask your CSUO / SUO to confirm your account.',
      'invalid_credentials' => 'Wrong email or password. Check them and try again.',
      'over_request_rate_limit' => 'Too many tries just now. Wait a minute, then try again.',
      'user_banned' => 'This account has been blocked. Ask your CSUO / SUO.',
      _ => _withReason("We couldn't sign you in.", code, message),
    };

/// What to tell a cadet when creating an account fails, by Supabase Auth error code.
String signUpMessage(String? code, String message) => switch (code) {
      'user_already_exists' || 'email_exists' => 'An account with this email already exists. Sign in instead.',
      'weak_password' => 'Choose a longer password: at least 8 characters, mixing letters and numbers.',
      'email_address_invalid' => 'That email address doesn\'t look right. Check it and try again.',
      'over_email_send_rate_limit' || 'email_address_not_authorized' =>
        'Sign-ups are paused: the unit\'s confirmation emails are switched on but email sending isn\'t set up. '
            'Tell your CSUO / SUO (they need to turn off "Confirm email" in Supabase).',
      'signup_disabled' => 'New accounts are switched off right now. Ask your CSUO / SUO.',
      'over_request_rate_limit' => 'Too many tries just now. Wait a minute, then try again.',
      _ => _withReason("We couldn't create your account.", code, message),
    };

String _withReason(String lead, String? code, String message) {
  final m = message.trim();
  if (m.isEmpty || m.length > 160) return '$lead Check your connection and try again.';
  return '$lead $m${code == null ? '' : ' ($code)'}';
}

abstract interface class AuthRepository {
  bool get isDemo;

  /// Users who become signed in outside the sign-in screen, e.g. by opening
  /// the email confirmation link.
  Stream<AppUser> get externalSignIns;
  Future<AppUser?> restoreSession();
  Future<AppUser> signInAs(AppRole role);
  Future<AppUser> signInWithPassword({required String email, required String password});

  /// Creates an account. Returns the signed-in user, or null when the project
  /// requires the email address to be confirmed first.
  Future<AppUser?> signUp({required String email, required String password, required String fullName});

  /// Joins the unit whose code the ANO shared, and returns the updated user.
  Future<AppUser> joinUnit(String code);

  /// Saves the member's own name, rank, regimental number, wing, division
  /// and training year, and returns the saved user.
  Future<AppUser> updateProfile(AppUser updated);
  Future<void> signOut();
}

/// Thrown with a message that is safe to show to the user.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Demo mode: pick a role, get a sample user. Nothing leaves the device.
class DemoAuthRepository implements AuthRepository {
  @override
  bool get isDemo => true;

  @override
  Stream<AppUser> get externalSignIns => const Stream.empty();

  @override
  Future<AppUser?> restoreSession() async => null;

  @override
  Future<AppUser> signInAs(AppRole role) async => DemoData.forRole(role);

  @override
  Future<AppUser> signInWithPassword({required String email, required String password}) =>
      throw UnsupportedError('Password sign-in needs a Supabase backend.');

  @override
  Future<AppUser?> signUp({required String email, required String password, required String fullName}) =>
      throw UnsupportedError('Accounts need a Supabase backend.');

  @override
  Future<AppUser> joinUnit(String code) => throw UnsupportedError('Units need a Supabase backend.');

  @override
  Future<AppUser> updateProfile(AppUser updated) async => updated;

  @override
  Future<void> signOut() async {}
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get isDemo => false;

  @override
  Stream<AppUser> get externalSignIns => _client.auth.onAuthStateChange
      .where((s) => s.event == AuthChangeEvent.signedIn && s.session != null)
      .asyncMap((s) => _loadProfile(s.session!.user.id));

  @override
  Future<AppUser?> restoreSession() async {
    final user = _client.auth.currentUser;
    return user == null ? null : _loadProfile(user.id);
  }

  @override
  Future<AppUser> signInAs(AppRole role) =>
      throw UnsupportedError('Role picking is only available in demo mode.');

  @override
  Future<AppUser> signInWithPassword({required String email, required String password}) async {
    try {
      final res = await _client.auth.signInWithPassword(email: email, password: password);
      return await _loadProfile(res.user!.id);
    } on AuthException catch (e) {
      throw AuthFailure(signInMessage(e.code, e.message));
    }
  }

  @override
  Future<AppUser?> signUp({required String email, required String password, required String fullName}) async {
    try {
      final res = await _client.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
        emailRedirectTo: authRedirectUrl,
      );
      if (res.session == null || res.user == null) return null; // email confirmation pending
      return await _loadProfile(res.user!.id);
    } on AuthException catch (e) {
      throw AuthFailure(signUpMessage(e.code, e.message));
    }
  }

  @override
  Future<AppUser> joinUnit(String code) async {
    try {
      await _client.rpc('join_unit', params: {'code': code});
    } on PostgrestException catch (e) {
      throw AuthFailure(e.message.contains('Unknown unit code')
          ? "That code doesn't match a unit. Check it with your CSUO / SUO and try again."
          : e.message.contains('already belong')
              ? 'You already belong to a unit. Ask your CSUO / SUO if you need to move.'
              : "We couldn't join the unit just now. Try again in a moment.");
    }
    return _loadProfile(_client.auth.currentUser!.id);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<AppUser> updateProfile(AppUser updated) async {
    try {
      await _client.from('profiles').update(profileToRow(updated)).eq('id', updated.id);
    } on PostgrestException {
      throw const AuthFailure("We couldn't save your profile. Check your connection and try again.");
    }
    return _loadProfile(updated.id);
  }

  Future<AppUser> _loadProfile(String id) async {
    const full = 'id, full_name, role, rank, appointment, regimental_no, wing, division, training_year, unit_id, units(name)';
    const basic = 'id, full_name, role, rank, regimental_no, wing, division, training_year, unit_id, units(name)';
    try {
      try {
        return appUserFromRow(await _client.from('profiles').select(full).eq('id', id).single());
      } on PostgrestException catch (e) {
        // A database that hasn't had the appointments update yet.
        if (e.code != '42703' && !e.message.contains('appointment')) rethrow;
        return appUserFromRow(await _client.from('profiles').select(basic).eq('id', id).single());
      }
    } on PostgrestException catch (e) {
      throw AuthFailure(e.code == 'PGRST116'
          ? 'Your account exists but its cadet profile is missing. Ask your CSUO / SUO to check the backend.'
          : "Signed in, but we couldn't load your profile. Check your connection and try again.");
    }
  }

}
