// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page that is being filmed, over a business with one named customer, and the files its actions save: for the tests
// that read back what leaves the app during a recording.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/ui/app_text_field.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/demo_money.dart';
import '../../../helpers/mock_providers.dart';
import '../../../helpers/pdf_text.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/test_workspace_context.dart';

/// The true name of the one customer, who is a member too.
const colette = 'Colette Marchand';

/// What a page calls them while it is filmed.
final inventedColette = recordingName('member-1', colette);

/// A file as it was saved.
typedef SavedDocument = ({String name, Uint8List bytes});

/// The business in [country] with its one named member and the [features] it switched on.
FakeWorkspaceRepository filmedBusiness(Set<String> features, String country) {
  final business = FakeWorkspaceRepository.withWorkspace(featureFlags: {for (final key in features) key: true})
    ..memberNames['member-1'] = colette;
  business.workspaces[0] = business.workspaces[0].copyWith(countryCode: country);
  return business;
}

/// The books of that business: one invoice to Colette, with the parties it froze.
Future<DemoMoney> filmedBooks() async {
  final money = DemoMoney();
  await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
  money.invoices[0] = money.invoices[0].copyWith(
    memberName: colette,
    memberAddress: '1 rue du Port\n34120 Pezenas',
    sellerParty: const InvoiceParty(
      name: 'Le Hameau',
      street: '2 place Haute',
      city: 'Pezenas',
      postalCode: '34120',
      country: 'FR',
      legalId: '303265045',
      vatId: 'FR40303265045',
      email: 'compta@hameau.example',
    ),
    buyerParty: const InvoiceParty(
      name: colette,
      street: '1 rue du Port',
      city: 'Pezenas',
      postalCode: '34120',
      country: 'FR',
      email: 'colette@marchand.example',
      memberNumber: 'M-0042',
    ),
  );
  return money;
}

/// Taps [action] on a filmed page over the books of [filmedBooks] and answers the files that were saved. [typed] is what
/// the fields of the opened form are given, by key, before [then] is tapped one after the other in it. [business] stands in for the one with [features] in [country].
Future<List<SavedDocument>> filmed(
  WidgetTester tester,
  Future<void> Function(BuildContext context, WidgetRef ref) action, {
  List<String> then = const [],
  Map<String, String> typed = const {},
  Set<String> features = const {},
  String country = 'FR',
  FakeWorkspaceRepository? business,
  List<Override> overrides = const [],
}) async {
  final saved = <SavedDocument>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          // the page that starts the action shows the people of the business, read before it is tapped
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(memberNamesProvider)
            ..watch(invoicePdfTemplateProvider)
            ..watch(memberProfilesProvider);
          return TextButton(
            key: const ValueKey('go'),
            onPressed: () => action(context, ref),
            child: const Text('go'),
          );
        },
      ),
    ),
    size: const Size(900, 2400),
    overrides: [
      ...standardTestOverrides(money: await filmedBooks(), workspace: business ?? filmedBusiness(features, country)),
      testReadyWorkspaceContext(),
      recordingPrivacyProvider.overrideWithValue(true),
      bookPeriodRepositoryProvider.overrideWithValue(FakeBookPeriodRepository(today: kTestNow)),
      bookProfileRepositoryProvider.overrideWithValue(FakeBookProfileRepository()),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved.add((name: fileName, bytes: bytes));
        return SavedFile('Download/$fileName');
      }),
      fileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved.add((name: fileName, bytes: bytes));
        return 'Download/$fileName';
      }),
      ...overrides,
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('go')));
  await tester.pumpAndSettle();
  for (final MapEntry(:key, value: text) in typed.entries) {
    // a field is known by its own key, or by the key it reports its errors under
    await tester.enterText(
      find.byWidgetPredicate((w) => w.key == ValueKey(key) || (w is AppTextField && w.fieldKey == key)),
      text,
    );
  }
  for (final key in then) {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }
  return saved;
}

/// Every word of a file by its name: the pages of a PDF, the files of an archive one by one, else the text.
Map<String, String> wordsOf(String name, Uint8List bytes) {
  if (name.endsWith('.pdf')) return {name: pdfPageLines(bytes).join('\n')};
  if (name.endsWith('.zip') || name.endsWith('.xlsx')) {
    return {
      for (final file in ZipDecoder().decodeBytes(bytes).files)
        if (file.isFile)
          for (final MapEntry(:key, :value)
              in wordsOf(file.name, Uint8List.fromList(file.content as List<int>)).entries)
            '$name/$key': value,
    };
  }
  return {name: utf8.decode(bytes, allowMalformed: true)};
}

/// No file of [words] holds the invented name, or a word of it that the true one does not have.
void nothingInvented(Map<String, String> words) {
  for (final MapEntry(key: file, value: text) in words.entries) {
    for (final word in [inventedColette, ...inventedColette.split(' ')]) {
      expect(text.toLowerCase(), isNot(contains(word.toLowerCase())), reason: file);
    }
  }
}
