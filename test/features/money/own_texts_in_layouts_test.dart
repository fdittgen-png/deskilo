// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business writes its own texts for its documents, and a design names them as
// {{ text.greeting }}. A letter says them wherever its layout names them, on
// screen and in its file, in the language the letter is written in.
import 'dart:typed_data';

import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';
import 'package:deskilo/features/workspace/presentation/member_admin/member_terms_actions.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_host.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_reports.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// A layout of the business that says its own greeting.
const _layout = '<report-layout><body><text>Greeting: {{ text.greeting }}</text></body></report-layout>';

/// The design of [kind] with that layout and a greeting in two languages.
InvoicePdfTemplate _greets(String kind) => InvoicePdfTemplate(
  layouts: {kind: _layout},
  texts: const {'greeting': 'A happy spring to you'},
  translations: const {'fr': InvoicePdfTemplate(texts: {'greeting': 'Un joyeux printemps'})},
);

/// The settings page, reduced to what a report asks of it.
class _Settings implements WorkspaceSettingsHost {
  _Settings(this.context, this.ref);

  @override
  final BuildContext context;
  @override
  final WidgetRef ref;
  @override
  bool get mounted => context.mounted;
  @override
  bool get busy => false;
  @override
  Future<void> whileBusy(Future<void> Function() action) => action();
  @override
  Future<void> runTool(String message, Future<void> Function() action) => action();
  @override
  void reseed() {}
  @override
  Future<({String brandRefused, bool whole})> applyImportedSettings(
    Workspace workspace,
    WorkspaceXmlData data,
    XmlImportProgress progress, {
    required bool switchTransferOn,
    String? profileXml,
  }) => throw StateError('a report imports nothing');
}

/// The text of the file that [make] hands to the device or to another app, for
/// a business that designed [template].
Future<String> _fileOf(
  WidgetTester tester,
  InvoicePdfTemplate template,
  Future<void> Function(BuildContext context, WidgetRef ref) make,
) async {
  final saved = <List<int>>[];
  final (:context, :ref, :shared) = await pumpLetterBusiness(tester, template: template, overrides: [
    fileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
      saved.add(bytes);
      return '/local/$fileName';
    }),
  ]);
  if (!context.mounted) throw StateError('the page is gone');
  Object? failed;
  make(context, ref).onError<Object>((e, _) => failed = e).ignore();
  await untilRealAndPumped(tester, () => failed != null || saved.isNotEmpty || shared.isNotEmpty, what: 'the file');
  expect(failed, isNull);
  await tester.pump(const Duration(seconds: 10));
  return pdfPageLines(Uint8List.fromList(saved.firstOrNull ?? shared.single.bytes)).join('\n');
}

/// The agreement of the one member, as the page of the member sends it.
Future<void> _agreement(BuildContext context, WidgetRef ref) async {
  final member = (await ref.read(workspaceMembersProvider.future)).first;
  if (context.mounted) await sendMemberAgreement(context, ref, member, 'Ana Martin');
}

/// The configuration of the business, in the language of the person at the screen.
Future<void> _configuration(BuildContext context, WidgetRef ref) => WorkspaceSettingsReports(_Settings(context, ref))
    .exportConfigPdf(ref.read(currentWorkspaceProvider).requireValue!);

/// The report on the business, in the language of the business.
Future<void> _report(BuildContext context, WidgetRef ref) =>
    WorkspaceSettingsReports(_Settings(context, ref)).exportWorkspaceReport();

void main() {
  setUp(designFallbacks.take);

  testWidgets('the quick view of a quote says the French greeting', (tester) async {
    await openBusinessLetter(tester, 'quote', template: _greets('quote'));
    await tester.tap(find.byKey(const ValueKey('quote-print-quick')));
    await tester.pumpAndSettle();
    expect(find.text('Greeting: Un joyeux printemps'), findsOneWidget);
  });

  testWidgets('the file of a quote says the French greeting', (tester) async {
    final shared = await openBusinessLetter(tester, 'quote', template: _greets('quote'));
    expect(await shareBusinessLetter(tester, 'quote', shared), contains('Greeting: Un joyeux printemps'));
  });

  for (final (kind, make, greeting) in [
    ('agreement', _agreement, 'Un joyeux printemps'),
    ('workspace', _report, 'Un joyeux printemps'),
    ('workspace_configuration', _configuration, 'A happy spring to you'),
  ]) {
    testWidgets('the file of the $kind says the greeting its layout names', (tester) async {
      expect(await _fileOf(tester, _greets(kind), make), contains('Greeting: $greeting'));
      expect(designFallbacks.take(), isFalse);
    });
  }

  testWidgets('a layout that names a text nobody wrote prints nothing in its place', (tester) async {
    final text = await _fileOf(tester, const InvoicePdfTemplate(layouts: {'agreement': _layout}), _agreement);
    expect(text, allOf(contains('Greeting:'), isNot(contains('spring'))));
  });
}
