// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- an instance client's status, family and the overview's
// blocker as named values, and what an unknown wire reads as.

import 'package:deskilo/features/mcp/domain/instance_operator.dart';
import 'package:deskilo/features/mcp/domain/mcp_onboarding.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a client status reads from its wire; anything else is waiting', () {
    for (final s in InstanceClientStatus.values) {
      expect(InstanceClientStatus.fromWire(s.wire), s);
    }
    expect(
      InstanceClientStatus.fromWire('suspended'),
      InstanceClientStatus.waiting,
    );
    expect(
      InstanceClient.fromJson({'client_id': 'c', 'status': 'active'}).approved,
      isTrue,
    );
    expect(
      InstanceClient.fromJson({'client_id': 'c', 'status': 'revoked'}).state,
      InstanceClientStatus.revoked,
    );
  });

  test('a family reads from its wire; anything else is none', () {
    for (final f in McpClientFamily.values) {
      expect(McpClientFamily.fromWire(f.wire), f);
    }
    expect(McpClientFamily.fromWire('gemini'), isNull);
    expect(McpClientFamily.fromWire(null), isNull);
  });

  test('a blocker this build has no words for is other', () {
    expect(
      InstanceBlocker.fromWire('no_database_administrator'),
      InstanceBlocker.noDatabaseAdministrator,
    );
    expect(InstanceBlocker.fromWire('no_vault'), InstanceBlocker.other);
  });
}
