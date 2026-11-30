import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/auth_repository.dart';

void main() {
  test('sign-up email problems explain what to fix', () {
    expect(signUpMessage('over_email_send_rate_limit', 'email rate limit exceeded'), contains('Confirm email'));
    expect(signUpMessage('email_address_not_authorized', 'Email address not authorized'), contains('Confirm email'));
    expect(signUpMessage('email_exists', ''), contains('already exists'));
  });

  test('unknown errors show the real reason', () {
    expect(signUpMessage('weird_code', 'Database error saving new user'), contains('Database error saving new user'));
    expect(signInMessage(null, ''), contains('connection'));
    expect(signInMessage('invalid_credentials', 'Invalid login credentials'), contains('Wrong email or password'));
  });
}
