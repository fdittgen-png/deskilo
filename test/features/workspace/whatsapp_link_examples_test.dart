// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invitation into a WhatsApp group looks like, judged by the app's field. The examples stand once, in the database test: there
// the server judges them, here the app does.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final examples = jsonDecode(
    File('supabase/tests/database/1468_whatsapp_groups.sql').readAsStringSync().split(r'$examples$')[1],
  ) as List<dynamic>;

  test('the examples hold invitations and others', () {
    expect({for (final example in examples) (example as List)[2]}, {true, false});
  });

  for (final example in examples.cast<List<dynamic>>()) {
    final [why as String, link as String, invitation as bool] = example;
    test('$why: ${invitation ? 'an invitation' : 'none'}', () => expect(WhatsappGroupRules.isInvitation(link), invitation));
  }

  test('a field may also stay empty', () {
    expect(WhatsappGroupRules.isValid(''), isTrue);
    expect(WhatsappGroupRules.isValid('https://chat.whatsapp.com/EveryCode1/more'), isFalse);
  });
}
