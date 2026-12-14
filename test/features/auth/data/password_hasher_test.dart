import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/local/password_hasher.dart';

void main() {
  test('the hash is hex and does not contain the password', () {
    final salted = PasswordHasher.create('my-secret-pass');
    expect(salted.hash, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(salted.hash, isNot(contains('my-secret-pass')));
    expect(salted.salt, isNotEmpty);
  });

  test('the same password gets a different salt and hash each time', () {
    final a = PasswordHasher.create('same-password');
    final b = PasswordHasher.create('same-password');
    expect(a.salt, isNot(b.salt));
    expect(a.hash, isNot(b.hash));
  });

  test('matches accepts the right password and nothing else', () {
    final salted = PasswordHasher.create('Right-Password-1');
    expect(PasswordHasher.matches('Right-Password-1', salted), isTrue);
    for (final wrong in ['right-password-1', 'Right-Password-1 ', '', 'x']) {
      expect(PasswordHasher.matches(wrong, salted), isFalse, reason: wrong);
    }
  });

  test('a tampered hash of another length never matches', () {
    const bad = SaltedHash(salt: 'abc', hash: 'short');
    expect(PasswordHasher.matches('anything', bad), isFalse);
  });

  test('works with non-Latin passwords', () {
    final salted = PasswordHasher.create('סיסמה-חזקה-123');
    expect(PasswordHasher.matches('סיסמה-חזקה-123', salted), isTrue);
    expect(PasswordHasher.matches('סיסמה-חזקה-124', salted), isFalse);
  });
}
