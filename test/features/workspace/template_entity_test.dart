// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the template entities this build names are entities of the
// field registry, and an unknown one keeps the server's sentence.

import 'package:deskilo/features/workspace/domain/template_field_registry.dart';
import 'package:deskilo/features/workspace/domain/template_publication.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every named entity is an entity of the field registry', () {
    for (final e in TemplateEntity.values) {
      if (e == TemplateEntity.other) continue;
      expect(entityProcesses.containsKey(e.wire), isTrue, reason: e.wire);
    }
  });

  test('an entity this build does not name reads as other', () {
    expect(TemplateEntity.fromWire('loyalty_future'), TemplateEntity.other);
    expect(TemplateEntity.fromWire(''), TemplateEntity.other);
    expect(
      const NeverPublished(entity: 'invitations', reason: 'r').kind,
      TemplateEntity.invitations,
    );
  });
}
