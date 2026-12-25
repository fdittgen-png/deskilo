// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The export of a business holds the original of every invoice it received, byte for byte, and its own list names what is
// missing. Proven on the finished ZIP, as somebody opens it.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/workspace/presentation/excel_export.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A PDF with zero bytes and bytes that are no text.
final _pdf = Uint8List.fromList([...ascii.encode('%PDF-1.7\n'), 0, 0, 255, 254, 0, 13, 10, 0]);

/// An XML in ISO-8859-1: its accents are one byte each, which no UTF-8 text has.
final _latin = latin1.encode('<?xml version="1.0" encoding="ISO-8859-1"?><Invoice><Name>Papeterie Dupré & Söhne</Name></Invoice>');

/// The received documents, of which some cannot be read, over a list that can fail.
class _Received extends FakeEInvoiceInboxRepository {
  final Set<String> lost = {};
  Exception? listFails;

  /// A document that arrived with [bytes].
  void arrived(String id, DeliveryFileKind kind, Uint8List bytes) => deliveries.add(
    DemoDelivery(id: id, arrivedAt: DateTime.utc(2026, 12, 20), fileName: '../../evil.exe', kind: kind, bytes: bytes),
  );

  @override
  Future<List<EInvoiceOriginal>> fetchOriginals(String workspaceId, {EInvoiceOriginal? after, required int limit}) =>
      switch (listFails) {
        final failed? => throw failed,
        null => super.fetchOriginals(workspaceId, after: after, limit: limit),
      };

  @override
  Future<Uint8List?> fetchOriginalBytes(EInvoiceOriginal original) =>
      lost.contains(original.id) ? throw Exception('the connection dropped') : super.fetchOriginalBytes(original);
}

/// Exports the business and answers the opened ZIP and its manifest.
Future<(Archive, Map<String, Object?>)> _export(
  WidgetTester tester,
  _Received received, {
  Map<String, bool> featureFlags = const {'einvoiceCustomerDelivery': true},
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: featureFlags);
  Uint8List? saved;
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          // as in the settings, where the open business and its switches are known before anybody exports
          ref.watch(enabledFeaturesSyncProvider);
          return TextButton(
            onPressed: () => exportWorkspaceExcel(context, ref, workspace.workspaces.first),
            child: const Text('export'),
          );
        },
      ),
    ),
    overrides: [
      ...standardTestOverrides(
        workspace: workspace,
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        workspaceFiles: FakeWorkspaceFiles({'plan.png': [1, 2]}),
      ),
      eInvoiceInboxRepositoryProvider.overrideWithValue(received),
      fileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved = bytes;
        return '/local/$fileName';
      }),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('export'));
  await tester.pumpAndSettle();
  final zip = ZipDecoder().decodeBytes(saved!);
  final manifest = jsonDecode(utf8.decode(zip.findFile('manifest.json')!.content as List<int>));
  return (zip, manifest as Map<String, Object?>);
}

/// The files of [zip] in the folder of the received invoices.
List<String> _received(Archive zip) => [
  for (final f in zip.files)
    if (f.name.startsWith('e-invoices-received/')) f.name.split('/').last,
];

void main() {
  final en = AppLocalizationsEn();

  testWidgets('both originals are in the ZIP unchanged, under our names, with their hashes', (tester) async {
    final received = _Received()
      ..arrived('d1', DeliveryFileKind.pdf, _pdf)
      ..arrived('d2', DeliveryFileKind.xml, _latin);
    final (zip, manifest) = await _export(tester, received);
    expect(_received(zip), ['einvoice_deliveries-d1.pdf', 'einvoice_deliveries-d2.xml']);
    expect(zip.findFile('e-invoices-received/einvoice_deliveries-d1.pdf')!.content, _pdf);
    expect(zip.findFile('e-invoices-received/einvoice_deliveries-d2.xml')!.content, _latin);
    expect(zip.findFile('files/plan.png')!.content, [1, 2]);
    expect(manifest['files'], [
      {'path': 'files/plan.png', 'bytes': 2, 'sha256': sha256.convert([1, 2]).toString()},
      {
        'path': 'e-invoices-received/einvoice_deliveries-d1.pdf',
        'bytes': _pdf.length,
        'sha256': sha256.convert(_pdf).toString(),
      },
      {
        'path': 'e-invoices-received/einvoice_deliveries-d2.xml',
        'bytes': _latin.length,
        'sha256': sha256.convert(_latin).toString(),
      },
    ]);
    expect(manifest['files_not_read'], isEmpty);
    expect(find.textContaining('/local/deskilo-export'), findsOneWidget);
  });

  testWidgets('one that fails in the middle stands in the list with its reason, and the person hears of it', (tester) async {
    final received = _Received()
      ..arrived('d1', DeliveryFileKind.pdf, _pdf)
      ..arrived('d2', DeliveryFileKind.pdf, _pdf)
      ..arrived('d3', DeliveryFileKind.xml, _latin)
      ..lost.add('d2');
    final (zip, manifest) = await _export(tester, received);
    expect(_received(zip), ['einvoice_deliveries-d1.pdf', 'einvoice_deliveries-d3.xml']);
    expect(manifest['files_not_read'], [
      {
        'path': 'e-invoices-received/einvoice_deliveries-d2.pdf',
        'reason': 'not_read',
        'words': en.workspaceExportOriginalsNotRead,
      },
    ]);
    // the notice of the saved file goes first
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(find.text(en.workspaceExportOriginalsMissing), findsOneWidget);
  });

  for (final (what, failure, reason, words) in [
    ('that fails', Exception('the connection dropped'), 'list_not_read', en.workspaceExportOriginalsListNotRead),
    (
      'a server does not know',
      const PostgrestException(message: 'not found', code: PgCode.pgrstFunctionNotFound),
      'not_yet_possible',
      en.workspaceExportOriginalsNotYet,
    ),
  ]) {
    testWidgets('a list $what is named in the archive, which is made all the same', (tester) async {
      final (zip, manifest) = await _export(tester, _Received()..listFails = failure);
      expect(_received(zip), isEmpty);
      expect(zip.findFile('workspace.xlsx'), isNotNull);
      expect(manifest['files_not_read'], [
        {'path': 'e-invoices-received/', 'reason': reason, 'words': words},
      ]);
    });
  }

  testWidgets('where nobody receives e-invoices, a server that does not know the list yet is no notice', (tester) async {
    final (_, manifest) = await _export(
      tester,
      _Received()..listFails = const PostgrestException(message: 'not found', code: PgCode.pgrstFunctionNotFound),
      featureFlags: const {'einvoiceCustomerDelivery': false},
    );
    expect(manifest['files_not_read'], hasLength(1));
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(find.text(en.workspaceExportOriginalsMissing), findsNothing);
  });

  testWidgets('a business without e-invoicing: no folder, nothing missing, and no notice', (tester) async {
    final (zip, manifest) = await _export(tester, _Received(), featureFlags: const {'einvoiceCustomerDelivery': false});
    expect(_received(zip), isEmpty);
    expect(manifest['files_not_read'], isEmpty);
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(find.text(en.workspaceExportOriginalsMissing), findsNothing);
  });
}
