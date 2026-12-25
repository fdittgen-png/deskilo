// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word the auth server names an identity with is read once, through its enum; a word of tomorrow is no e-mail.
import 'package:deskilo/features/auth/domain/social_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('e-mail is known by its word; any other word is unknown, never e-mail', () {
    expect(IdentityKind.fromWire('email'), IdentityKind.email);
    for (final word in ['phone', 'google', 'Email', '']) {
      expect(IdentityKind.fromWire(word), IdentityKind.unknown, reason: word);
    }
  });
}
