// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web app starts with English alone in memory. A person who reads English and prints a French invoice gets it in French,
// and where French cannot be fetched nothing is printed: never the same invoice in another language.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/accounting_export.dart';
import 'package:deskilo/features/money/presentation/document_policies.dart';
import 'package:deskilo/features/money/presentation/invoice_original_document.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'support/filmed_documents.dart';

/// Saves the PDF of the one invoice, as its button does.
Future<void> _download(BuildContext context, WidgetRef ref) async {
  final invoices = await ref.read(shownInvoicesReadProvider);
  if (context.mounted) await downloadInvoicePdf(context, ref, invoices.single);
}

/// The French business, whose documents are in French.
FakeWorkspaceRepository _french() {
  final business = filmedBusiness(const {}, 'FR');
  business.workspaces[0] = business.workspaces[0].copyWith(defaultLocale: 'fr');
  return business;
}

/// The archive of the year, as the export's menu starts it.
Future<void> _archive(BuildContext context, WidgetRef ref) async {
  final invoices = await ref.read(shownInvoicesReadProvider);
  if (context.mounted) await exportAccountingFile(context, ref, invoices, label: '2026', format: archiveBundleFormat);
}

/// Today's copy of the one invoice, as its menu saves it.
Future<void> _copy(BuildContext context, WidgetRef ref) async {
  final invoices = await ref.read(shownInvoicesReadProvider);
  if (context.mounted) await InvoiceDocumentFlow(context, ref).copyWithPaymentStatus(invoices.single);
}

/// The file of the one invoice as one issued before originals were kept: drawn anew each time.
Future<void> _drawn(BuildContext context, WidgetRef ref) async {
  final invoice = (await ref.read(shownInvoicesReadProvider)).single.copyWith(keepsOriginal: false);
  await readDocumentPolicies(ref);
  if (!context.mounted) return;
  await runGuarded(
    context,
    domain: 'money',
    message: 'invoice download failed',
    errorText: 'failed',
    action: () async {
      final file = await InvoiceDocumentFlow(context, ref).fileFor(invoice, const []);
      if (!context.mounted) return;
      await savePdfToDownloads(context, ref, bytes: Uint8List.fromList(file.bytes), fileName: file.fileName);
    },
  );
}

void main() {
  late AppLocalizations french;
  setUp(() => french = lookupAppLocalizations(const Locale('fr')));
  tearDown(() async {
    forgetFetchedLanguages();
    for (final l in AppLocalizations.supportedLocales) {
      await loadAppLocalizations(l);
    }
  });

  testWidgets('a person who reads English prints a French invoice in French', (tester) async {
    final asked = <String>[];
    forgetFetchedLanguages(beforeFetch: (language) async => asked.add(language));
    final saved = await filmed(tester, _download, business: _french());

    final words = wordsOf(saved.single.name, saved.single.bytes).values.join();
    expect(words, contains(french.invoicePdfIssuedOn));
    expect(words, isNot(contains(englishL10n.invoicePdfIssuedOn)));
    expect(asked, ['fr'], reason: 'one language is needed, one is fetched');
  });

  testWidgets('French cannot be fetched: nothing is printed, it says so, and the next try prints it', (tester) async {
    var broken = true;
    forgetFetchedLanguages(beforeFetch: (_) async {
      if (broken) throw StateError('no network');
    });
    final saved = await filmed(tester, _download, business: _french());
    expect(saved, isEmpty);
    expect(find.byType(SnackBar), findsOneWidget);

    broken = false;
    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    expect(wordsOf(saved.single.name, saved.single.bytes).values.join(), contains(french.invoicePdfIssuedOn));
  });

  testWidgets('a document never carries the logo of the business shown in between', (tester) async {
    final (fetch, picture) = (Completer<void>(), Completer<Uint8List?>());
    var waits = false;
    forgetFetchedLanguages(beforeFetch: (_) {
      waits = true;
      return fetch.future;
    });
    final business = filmedBusiness({WorkspaceFeature.invoicePdfTemplate.name}, 'FR');
    business.workspaces[0] = business.workspaces[0].copyWith(defaultLocale: 'fr');
    business.workspaces.add(business.workspaces.first.copyWith(id: 'ws-2', name: 'Autre maison'));
    final asked = <String>[];
    final saved = await filmed(
      tester,
      _drawn,
      business: business,
      overrides: [
        invoicePdfTemplateProvider.overrideWith(
          (ref) async => const InvoicePdfTemplate(header: '![logo]\n# {{ number }}', body: '{{ net_total }}'),
        ),
        reportImageBytesProvider.overrideWith((ref, name) {
          asked.add(name);
          return picture.future;
        }),
      ],
    );
    expect(waits, isTrue, reason: 'it waits for French');
    expect(saved, isEmpty);

    final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('go'))));
    Future<void> open(String id) async {
      await container.read(activeWorkspaceIdProvider.notifier).select(id);
      await tester.pumpAndSettle();
    }

    // The page is drawn while the other business is shown, and ends when the first one is back.
    await open('ws-2');
    fetch.complete();
    await tester.pumpAndSettle();
    await open('ws-1');
    if (!picture.isCompleted) picture.complete(null);
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(asked, isEmpty, reason: 'no picture of the other business is even asked for');
    expect(find.byType(SnackBar), findsNothing);

    // The same document, asked for again where it belongs, has its logo and is made.
    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    expect(asked, contains('logo'));
    expect(saved, hasLength(1));
  });

  for (final (what, action) in [('an accounting export', _archive), ('a copy of an invoice', _copy)]) {
    testWidgets('$what stops when the business is changed while French is being fetched', (tester) async {
      final fetch = Completer<void>();
      var asked = false;
      forgetFetchedLanguages(beforeFetch: (_) {
        asked = true;
        return fetch.future;
      });
      final business = _french();
      business.workspaces.add(business.workspaces.first.copyWith(id: 'ws-2', name: 'Autre maison'));
      final saved = await filmed(tester, action, business: business);
      expect(asked, isTrue, reason: 'it waits for French');
      expect(saved, isEmpty);

      final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('go'))));
      await container.read(activeWorkspaceIdProvider.notifier).select('ws-2');
      await tester.pumpAndSettle();
      expect(container.read(currentWorkspaceProvider).requireValue!.id, 'ws-2');
      fetch.complete();
      await tester.pumpAndSettle();
      expect(saved, isEmpty, reason: 'the invoices of one business under the name of another');
      expect(find.byType(SnackBar), findsNothing, reason: 'the person left that business: nothing to tell');

      // The same action goes through where the business stays.
      await container.read(activeWorkspaceIdProvider.notifier).select('ws-1');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pumpAndSettle();
      expect(saved, hasLength(1));
    });
  }
}
