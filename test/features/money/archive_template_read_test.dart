// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The archive of a year is printed with the business's own document texts: an archive started before they are read waits
// for them, and one whose texts cannot be read says so and saves nothing.
import 'dart:async';

import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/accounting_export.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_invoices.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'support/filmed_documents.dart';

/// Words only the business's own texts hold.
const _own = 'Merci de votre confiance au Hameau';

/// The texts of the business.
const _template = InvoicePdfTemplate(header: '# {{ number }}', footer: _own);

/// The archive of the shown invoices, as the export's menu starts it.
Future<void> _archive(BuildContext context, WidgetRef ref) async {
  final invoices = await ref.read(shownInvoicesReadProvider);
  if (context.mounted) await exportAccountingFile(context, ref, invoices, label: '2026', format: archiveBundleFormat);
}

/// The business prints with its own texts.
final _features = {WorkspaceFeature.invoicePdfTemplate.name};

/// The template read by [read] in the place of the stored one.
List<Override> _reading(Future<InvoicePdfTemplate> Function() read) => [
  invoicePdfTemplateProvider.overrideWith((ref) => read()),
];

void main() {
  testWidgets('an archive started before the template is read waits for it, and prints with it', (tester) async {
    final template = Completer<InvoicePdfTemplate>();
    final saved = await filmed(tester, _archive, features: _features, overrides: _reading(() => template.future));
    expect(saved, isEmpty, reason: 'nothing is written before the template is read');
    expect(find.byType(SnackBar), findsNothing, reason: 'it waits, it does not fail');

    template.complete(_template);
    await tester.pumpAndSettle();
    final words = wordsOf(saved.single.name, saved.single.bytes);
    final documents = [for (final e in words.entries) if (e.key.endsWith('.pdf')) e.value];
    expect(documents, isNotEmpty);
    expect(documents.single, contains(_own));
  });

  testWidgets('an archive whose template cannot be read says so and saves nothing; Try again reads it again', (
    tester,
  ) async {
    var answers = false;
    final saved = await filmed(
      tester,
      _archive,
      features: _features,
      overrides: _reading(() async => answers ? _template : throw StateError('the template could not be read')),
    );
    expect(saved, isEmpty);
    expect(find.text('This could not be loaded. Try again.'), findsOneWidget);

    answers = true;
    await tester.tap(find.byKey(const ValueKey('print-read-retry')));
    await tester.pumpAndSettle();
    expect(wordsOf(saved.single.name, saved.single.bytes).values.join(), contains(_own));
  });
}
