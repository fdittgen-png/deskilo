// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the app is being filmed the true names are read apart from the names of the pages. When that read fails, nothing
// is saved and the person is told; Retry asks for the names again, and the document is saved with the true ones.
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/accounting_export.dart';
import 'package:deskilo/features/money/presentation/accounting_export_fec.dart';
import 'package:deskilo/features/money/presentation/screens/money_member_documents.dart';
import 'package:deskilo/features/money/providers/recorded_invoices.dart';
import 'package:deskilo/features/workspace/providers/workspace_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'support/filmed_documents.dart';

/// The business of the filmed page, whose next read of the names fails once when a test asks for it.
class _Business extends FakeWorkspaceRepository {
  _Business() : super(workspaces: filmedBusiness(const {}, 'FR').workspaces) {
    serverDefaultWorkspaceId = 'ws-1';
    memberNames['member-1'] = colette;
  }

  /// Whether the next read fails.
  bool failNext = false;

  @override
  Future<Map<String, String>> fetchMemberNames(String workspaceId) async {
    if (failNext) {
      failNext = false;
      throw StateError('the names are not there');
    }
    return super.fetchMemberNames(workspaceId);
  }
}

void main() {
  /// Runs [action] while the names cannot be read once, sees that nothing was saved, and reads the file Retry and then
  /// the taps of [then] save.
  Future<void> retried(
    WidgetTester tester,
    Future<void> Function(BuildContext context, WidgetRef ref) action, {
    List<String> then = const [],
  }) async {
    final business = _Business();
    final saved = await filmed(tester, business: business, (context, ref) {
      business.failNext = true;
      return action(context, ref);
    });
    expect(saved, isEmpty);
    expect(business.failNext, isFalse, reason: 'the names were asked for');
    for (final key in ['print-read-retry', ...then]) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    final words = wordsOf(saved.single.name, saved.single.bytes);
    expect(words.values.single, contains(colette));
    nothingInvented(words);
  }

  testWidgets('an accounting file is saved with the true names after Retry', (tester) async {
    await retried(tester, (context, ref) async {
      final invoices = await ref.read(shownInvoicesReadProvider);
      if (!context.mounted) return;
      final formats = exportFormatsOf(ref, 'FR', reference: requireWorkspaceTaxReference(ref));
      final trail = formats.firstWhere((f) => f.kind == ExportKind.auditTrail);
      await exportAccountingFile(context, ref, invoices, label: '2026', format: trail);
    });
  });

  testWidgets('a letter of the member is saved with the true name after Retry', (tester) async {
    await retried(
      tester,
      (context, ref) => MoneyMemberDocuments(tester.state(find.byType(Scaffold)), ref).memberDoc('payments', '2026-06'),
      then: ['member-doc-download'],
    );
  });

  testWidgets('the bill of a month is saved with the true name after Retry', (tester) async {
    await retried(
      tester,
      (context, ref) async => MoneyMemberDocuments(tester.state(find.byType(Scaffold)), ref).exportBill(
        const Statement(
          period: '2026-06',
          subscriptionPct: 100,
          feeCents: 12000,
          includedHalfDays: 40,
          openDays: 20,
          usedHalfDays: 0,
          extraHalfDays: 0,
          overageCents: 0,
          creditsCents: 0,
          balanceCents: -12000,
        ),
        month: DateTime(2026, 6),
        nowPeriod: '2026-12',
      ),
      then: ['bill-export-download'],
    );
  });
}
