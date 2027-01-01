// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guides send an owner to the page where a workspace decides what
// assistants may do, so they say what that page shows, in every language. The
// user guide names every group of operations, in the page's order and words,
// and no other. The setup guide says that an assistant helps to set a space up
// and names what has to be chosen for it: the groups those operations stand
// in, and the reach they need. A group added, renamed or moved, and not
// written in the guide, fails here.
import 'dart:io';

import 'package:deskilo/core/mcp/mcp_contract.g.dart';
import 'package:deskilo/features/mcp/application/mcp_policy_editor.dart';
import 'package:deskilo/features/mcp/presentation/mcp_operation_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// The section of [chapter] under [anchor], up to the next one.
String _section(String chapter, String anchor) {
  final parts = File(chapter)
      .readAsStringSync()
      .split('<!-- anchor: $anchor -->');
  expect(parts, hasLength(2), reason: 'the section $anchor left $chapter');
  return parts.last.split('<!-- anchor: ').first;
}

List<String> _bold(String text) => [
  for (final label in RegExp(r'\*\*(.+?)\*\*').allMatches(text))
    label.group(1)!,
];

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    final l10n = lookupAppLocalizations(locale);
    String groupOf(McpOperationId operation) =>
        mcpOperationGroupLabel(l10n, mcpOperationGroup(operation.id));

    test('the user guide names the groups of operations as the page does '
        '($language)', () {
      final chapter = 'docs/guide/user/09-advanced.$language.md';
      final step = _section(
        chapter,
        'user.advanced.assistants-policy',
      ).split('\n').singleWhere((line) => line.startsWith('4. '));
      expect(_bold(step), [
        for (final group in mcpOperationGroups)
          mcpOperationGroupLabel(l10n, group),
      ], reason: 'correct step 4 in $chapter');
    });

    test('the setup guide names what an assistant needs to help with the '
        'setup ($language)', () {
      final chapter = 'docs/guide/setup/07-reports.$language.md';
      expect(
        _bold(_section(chapter, 'setup.reports.ai')),
        containsAll({
          l10n.setupLevelsTitle,
          groupOf(McpOperationId.applySetupLevels),
          groupOf(McpOperationId.createMembershipPlan),
          groupOf(McpOperationId.setPaymentInstructions),
          l10n.mcpPolicyCeilingWorkspace,
        }),
        reason: 'correct the paragraph on the setup in $chapter',
      );
    });
  }
}
