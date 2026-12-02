// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- a confirmation's target kind reads from its wire; a kind this
// build does not name (a setup write's own, or a newer one) is other.

import 'package:deskilo/features/mcp/domain/action_confirmation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each target kind reads back from its wire', () {
    for (final k in McpTargetKind.values) {
      if (k == McpTargetKind.other) continue;
      expect(McpTargetKind.fromWire(k.wire), k);
    }
  });

  test('a kind this build does not name is other', () {
    expect(McpTargetKind.fromWire('workspace_basics'), McpTargetKind.other);
    expect(McpTargetKind.fromWire(null), McpTargetKind.other);
    expect(McpTargetKind.fromWire(''), McpTargetKind.other);
  });
}
