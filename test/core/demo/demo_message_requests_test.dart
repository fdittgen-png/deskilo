// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4845 -- in the Demo, a message request is for the hosts who answer it: the
// owner and the administrator see Dov Meir's, a member decides nothing and
// sees none.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the hosts see the message request, a member does not', () async {
    final fixture = DemoFixture.build();
    for (final persona in [DemoPersona.owner, DemoPersona.admin]) {
      fixture.becomePersona(persona);
      expect(
        await fixture.messenger.myMessageRequests(),
        hasLength(1),
        reason: persona.name,
      );
    }
    fixture.becomePersona(DemoPersona.member);
    expect(await fixture.messenger.myMessageRequests(), isEmpty);
  });
}
