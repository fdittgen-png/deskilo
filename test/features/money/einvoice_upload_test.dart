// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's invoice as a PDF, uploaded into the inbox by hand: what is sent, what each answer means, and what the
// person reads, on a phone and on a wide screen. An XML goes the way it went before.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_pdf_invoice.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/application/einvoice_arrivals.dart';
import 'package:deskilo/features/money/data/einvoice_upload_answer.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_inbox_repository.dart';
import 'package:deskilo/features/money/data/supabase_purchase_repository.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_pdf_upload.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, SupabaseClient;

import '../../helpers/fake_file_drop.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The VAT number of the business that receives.
const _own = 'FR32123456789';

/// Both rights an upload needs.
const _filer = {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances};

/// The refusal without a key of the server's.
const _notYet = EInvoiceUploadRefusal.notYet;

/// A UBL invoice over 120 EUR for [buyer].
String _ubl(String number, {String buyer = _own}) =>
    '<?xml version="1.0" encoding="UTF-8"?><Invoice><ID>$number</ID><IssueDate>2026-12-01</IssueDate>'
    '<DocumentCurrencyCode>EUR</DocumentCurrencyCode>'
    '<AccountingSupplierParty><Party><PartyTaxScheme><CompanyID>FR40303265045</CompanyID></PartyTaxScheme>'
    '<PartyLegalEntity><RegistrationName>Papeterie Dupré</RegistrationName></PartyLegalEntity></Party></AccountingSupplierParty>'
    '<AccountingCustomerParty><Party><PartyTaxScheme><CompanyID>$buyer</CompanyID>'
    '<TaxScheme><ID>VAT</ID></TaxScheme></PartyTaxScheme></Party></AccountingCustomerParty>'
    '<TaxTotal><TaxAmount>20.00</TaxAmount></TaxTotal><LegalMonetaryTotal>'
    '<TaxExclusiveAmount>100.00</TaxExclusiveAmount><TaxInclusiveAmount>120.00</TaxInclusiveAmount>'
    '</LegalMonetaryTotal></Invoice>';

/// A PDF that carries [xml] as an attached file, [packed] or as it is; without one it has no invoice data.
Uint8List _pdf({String? xml, bool packed = true}) {
  final out = BytesBuilder()..add(latin1.encode('%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\n'));
  if (xml != null) {
    final content = packed ? ZLibEncoder().convert(utf8.encode(xml)) : utf8.encode(xml);
    final filter = packed ? '/Filter /FlateDecode ' : '';
    out
      ..add(latin1.encode('2 0 obj\n<< $filter/Type /EmbeddedFile /Length ${content.length} >>\nstream\n'))
      ..add(content)
      ..add(latin1.encode('\nendstream\nendobj\n'));
  }
  out.add(latin1.encode('%%EOF\n'));
  return out.takeBytes();
}

/// The inbox of the business: it counts what is uploaded, and can answer by [refusals] first or wait for [gate].
class _Inbox extends FakeEInvoiceInboxRepository {
  _Inbox() {
    ownNumbers = () => (vatId: _own, legalId: '');
    now = () => DateTime.utc(2026, 12, 20, 9);
  }

  /// The names of the files that reached the server.
  final List<String> uploads = [];
  final List<EInvoiceUploadRefusal> refusals = [];
  Completer<void>? gate;

  /// Whether the original cannot be fetched, so that nothing is filed.
  bool lost = false;

  /// What the upload ends with instead of an answer.
  Exception? failure;

  @override
  Future<EInvoiceUploadAnswer> uploadPdf(
    String workspaceId, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    uploads.add(fileName);
    await gate?.future;
    if (failure case final failed?) throw failed;
    if (refusals.isNotEmpty) return EInvoiceUploadRefused(refusals.removeAt(0));
    return super.uploadPdf(workspaceId, fileName: fileName, bytes: bytes);
  }

  @override
  Future<EInvoiceDeliveryFile> fetchDeliveryFile(String deliveryId) =>
      lost ? throw StateError('the connection dropped') : super.fetchDeliveryFile(deliveryId);
}

/// The part of the page under [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// The person's rights, which a test can take away while the page stands.
class _Rights extends Notifier<Set<WorkspacePermission>> {
  @override
  Set<WorkspacePermission> build() => _filer;

  /// Takes every right away.
  void takeAway() => state = const {};
}

final _rights = NotifierProvider<_Rights, Set<WorkspacePermission>>(_Rights.new);

/// Opens the inbox of the business 'ws'; "Add" hands over [picked].
Future<void> _open(
  WidgetTester tester,
  _Inbox inbox,
  XFileOf picked, {
  double width = 390,
  double textScale = 1,
  bool filming = false,
  FakeFileDrop? drop,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: const Scaffold(
          body: SingleChildScrollView(child: EInvoiceInboxSection(key: ValueKey('inbox-of-ws'), workspaceId: 'ws')),
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true}),
      ),
      myPermissionsProvider.overrideWith((ref) => ref.watch(_rights)),
      eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
      filePickerProvider.overrideWithValue((group) async => picked()),
      if (filming) recordingPrivacyProvider.overrideWithValue(true),
      ...?drop?.overrides(),
    ],
    size: Size(width, 2400),
  );
  await tester.pumpAndSettle();
}

/// What the file dialog hands over.
typedef XFileOf = FakeDroppedFile Function();

/// Presses "Add"; [settle] false leaves the upload running.
Future<void> _add(WidgetTester tester, {bool settle = true}) async {
  await tester.tap(_by('inbox-add'));
  if (settle) return tester.pumpAndSettle().then((_) {});
  await tester.pump();
  await tester.pump();
}

void main() {
  final en = AppLocalizationsEn();

  group('what goes to the server and what its answer means', () {
    /// The repository over a server that gives [answer], and the bodies that were sent.
    (SupabaseEInvoiceInboxRepository, List<(String, Object?)>) serverWith(int status, String answer) {
      final sent = <(String, Object?)>[];
      final client = SupabaseClient(
        'https://backend.example.test',
        'key',
        httpClient: MockClient((request) async {
          sent.add((request.url.pathSegments.last, request.method == 'POST' ? jsonDecode(request.body) : request.url.query));
          return http.Response(answer, status, headers: {'content-type': 'application/json'}, request: request);
        }),
      );
      addTearDown(client.dispose);
      return (SupabaseEInvoiceInboxRepository(client, SupabasePurchaseRepository(client)), sent);
    }

    test('the business, the action and the file, and never an invoice to send', () async {
      final (inbox, sent) = serverWith(200, '{"delivery_id":"d1","state":"waiting","reason":null}');
      final answer = await inbox.uploadPdf('ws', fileName: 'rechnung.pdf', bytes: utf8.encode('%PDF-1'));
      final (function, body) = sent.single;
      expect(function, 'send-e-invoice');
      expect(body, {
        'action': 'upload_pdf',
        'workspace_id': 'ws',
        'file_name': 'rechnung.pdf',
        'content_base64': 'JVBERi0x',
      });
      expect(
        answer,
        isA<EInvoiceUploadStored>()
            .having((a) => a.deliveryId, 'id', 'd1')
            .having((a) => a.outcome, 'outcome', (state: DeliveryState.waiting, reason: null)),
      );
    });

    for (final (status, body, refusal) in const [
      (400, '{"error":"not_a_pdf"}', EInvoiceUploadRefusal.notAPdf),
      (413, '{"error":"too_large"}', EInvoiceUploadRefusal.tooLarge),
      (413, 'Payload Too Large', EInvoiceUploadRefusal.tooLarge),
      (503, '{"error":"not_processed"}', EInvoiceUploadRefusal.notProcessed),
      (403, '{"error":"not_allowed"}', EInvoiceUploadRefusal.notAllowed),
      (403, '{"error":"delegated_token_refused"}', EInvoiceUploadRefusal.notAllowed),
      (409, '{"error":"feature_off"}', EInvoiceUploadRefusal.featureOff),
      (500, '{"error":"upload_failed"}', EInvoiceUploadRefusal.uploadFailed),
      // a function of before the upload, which takes it for a sending without an invoice
      (400, '{"error":"invoice_id and content_base64 required"}', _notYet),
      (403, '{"error":"not allowed to issue invoices in this workspace"}', _notYet),
      (409, '{"error":"development_workspace","detail":"…"}', _notYet),
      (409, '{"error":"not_configured","missing":["token"],"environment":"prod"}', _notYet),
      (404, '{"code":"NOT_FOUND"}', _notYet),
      // a success that is not the upload's
      (200, '{"status":"sent"}', _notYet),
    ]) {
      test('$status $body is ${refusal.name}', () {
        final Object? read = body.startsWith('{') ? jsonDecode(body) : body;
        expect(
          eInvoiceUploadFromAnswer(status, read),
          isA<EInvoiceUploadRefused>().having((a) => a.refusal, 'refusal', refusal),
        );
      });
    }

    test('a failure of another kind is thrown', () async {
      final (inbox, _) = serverWith(502, '{"message":"bad gateway"}');
      await expectLater(
        inbox.uploadPdf('ws', fileName: 'a.pdf', bytes: Uint8List(0)),
        throwsA(isA<FunctionException>().having((e) => e.status, 'status', 502)),
      );
    });

    test('an entry whose document was uploaded did not come from the platform', () async {
      final (inbox, sent) = serverWith(200, '[]');
      expect(await inbox.arrivedByPlatform('ws', 'i1'), isFalse);
      expect('${sent.single}', contains('provider=neq.upload'));
    });
  });

  group('a file is what its bytes say', () {
    for (final (what, bytes, pdf) in [
      ('a PDF', utf8.encode('%PDF-1.4'), true),
      ('a PDF after blank lines', utf8.encode('\r\n %PDF-1.4'), true),
      ('a PDF after a byte order mark', Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('%PDF-1.4')]), true),
      ('an XML', utf8.encode('<Invoice/>'), false),
      ('nothing', Uint8List(0), false),
    ]) {
      test('$what: $pdf', () => expect(isPdfFile(bytes), pdf));
    }
  });

  group('the Demo reads the invoice inside', () {
    test('packed, as it is, and none', () {
      expect(demoInvoiceInPdf(_pdf(xml: _ubl('A-1'))), _ubl('A-1'));
      expect(demoInvoiceInPdf(_pdf(xml: _ubl('A-1'), packed: false)), _ubl('A-1'));
      expect(demoInvoiceInPdf(_pdf(xml: '<Letter/>')), isNull);
      expect(demoInvoiceInPdf(_pdf()), isNull);
    });
  });

  group('the upload', () {
    test('a PDF over the limit is not sent', () async {
      final inbox = _Inbox();
      final long = Uint8List(eInvoiceUploadMaxBytes + 1)..setAll(0, utf8.encode('%PDF-'));
      final answer = await EInvoiceArrivals(inbox).upload('ws', fileName: 'a.pdf', bytes: long);
      expect(answer, isA<EInvoiceUploadRefused>().having((a) => a.refusal, 'refusal', EInvoiceUploadRefusal.tooLarge));
      expect(inbox.uploads, isEmpty);
    });
  });

  for (final width in const [390.0, 1440.0]) {
    group('at ${width.toInt()} px', () {
      testWidgets('a PDF whose name says XML is filed, and sent again it is already here', (tester) async {
        final inbox = _Inbox();
        await _open(tester, inbox, () => FakeDroppedFile('facture.xml', bytes: _pdf(xml: _ubl('F-7'))), width: width);
        await _add(tester);
        expect(find.text(en.eInvoiceUploadToDecide), findsOneWidget);
        expect(find.text('Papeterie Dupré · F-7'), findsOneWidget);
        expect(_by('arrived-einvoices'), findsNothing);

        await _add(tester);
        expect(find.text(en.refusalInboxAlreadyHere), findsOneWidget);
        expect(inbox.documents, hasLength(1));
      });

      testWidgets('without invoice data it stays among the arrived ones with its file', (tester) async {
        final inbox = _Inbox();
        await _open(tester, inbox, () => FakeDroppedFile('scan.pdf', bytes: _pdf()), width: width, textScale: 2);
        await _add(tester);
        expect(find.text(en.eInvoiceArrivedNoData), findsOneWidget);
        expect(find.descendant(of: _by('arrived-einvoices'), matching: find.text('scan.pdf')), findsOneWidget);
        expect(find.text('Arrived, not in your inbox'), findsOneWidget);
        expect(_by('arrived-save-demo-upload-1'), findsOneWidget);
        expect(inbox.documents, isEmpty);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('one for another company, and an invoice that is here under another file, are set aside in words', (tester) async {
    final inbox = _Inbox();
    var next = _pdf(xml: _ubl('X-1', buyer: 'FR83404833048'));
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: next));
    await _add(tester);
    expect(find.text(en.eInvoiceArrivedOtherCompany), findsOneWidget);
    expect(_by('arrived-all-the-same-demo-upload-1'), findsOneWidget);

    next = _pdf(xml: _ubl('F-7'));
    await _add(tester);
    // the same supplier and number, in another document
    next = _pdf(xml: _ubl('F-7').replaceFirst('2026-12-01', '2026-12-02'));
    await _add(tester);
    // the snack bar, and the line among the arrived ones
    expect(find.textContaining(en.eInvoiceArrivedAlreadyHere), findsWidgets);
    expect(inbox.documents.map((d) => d.number), ['F-7']);
  });

  testWidgets('a PDF that is dropped goes the same way, and an XML the way it went before', (tester) async {
    final inbox = _Inbox();
    final drop = FakeFileDrop();
    await _open(tester, inbox, () => FakeDroppedFile('x'), drop: drop, width: 1440);
    drop.drop(DroppedItems([FakeDroppedFile('facture.pdf', bytes: _pdf(xml: _ubl('F-7')))]));
    await tester.pumpAndSettle();
    expect(find.text(en.eInvoiceUploadToDecide), findsOneWidget);
    drop.drop(DroppedItems([FakeDroppedFile('b.xml', bytes: utf8.encode(_ubl('B-2')))]));
    await tester.pumpAndSettle();
    expect(inbox.uploads, ['facture.pdf']);
    expect(inbox.documents.map((d) => d.number), ['B-2', 'F-7']);
  });

  testWidgets('each refusal has a sentence of its own, and nothing is added', (tester) async {
    expect({for (final r in EInvoiceUploadRefusal.values) uploadRefusalText(en, r)}, hasLength(EInvoiceUploadRefusal.values.length));
    final inbox = _Inbox();
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: _pdf()));
    for (final refusal in EInvoiceUploadRefusal.values) {
      inbox.refusals.add(refusal);
      await _add(tester);
      expect(find.text(uploadRefusalText(en, refusal)), findsOneWidget, reason: refusal.name);
      expect(_by('inbox-upload-again'), refusal == EInvoiceUploadRefusal.notProcessed ? findsOneWidget : findsNothing);
    }
    expect(inbox.deliveries, isEmpty);
  });

  testWidgets('one that was not read in time is sent again by a button', (tester) async {
    final inbox = _Inbox()..refusals.add(EInvoiceUploadRefusal.notProcessed);
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: _pdf(xml: _ubl('F-7'))));
    await _add(tester);
    await tester.tap(_by('inbox-upload-again'));
    await tester.pumpAndSettle();
    expect(inbox.uploads, ['a.pdf', 'a.pdf']);
    expect(find.text('Papeterie Dupré · F-7'), findsOneWidget);
  });

  testWidgets('without an answer it says so; the next try goes through', (tester) async {
    final inbox = _Inbox()..failure = const FunctionException(status: 502);
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: _pdf(xml: _ubl('F-7'))));
    await _add(tester);
    expect(_by('inbox-uploading'), findsNothing);
    expect(find.text(en.eInvoiceUploadToDecide), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    inbox.failure = null;
    await _add(tester);
    expect(find.text('Papeterie Dupré · F-7'), findsOneWidget);
  });

  testWidgets('one that was stored and could not be filed waits, and the next opening files it', (tester) async {
    final inbox = _Inbox()..lost = true;
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: _pdf(xml: _ubl('F-7'))));
    await _add(tester);
    expect(find.text(en.eInvoiceArrivedWaiting), findsOneWidget);
    expect(inbox.deliveries.single.state, DeliveryState.waiting);
    inbox.lost = false;
    await tester.pumpWidget(const SizedBox());
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf'));
    expect(inbox.documents.single.number, 'F-7');
  });

  testWidgets('while it runs the page says so, and no second one starts', (tester) async {
    final inbox = _Inbox()..gate = Completer();
    final drop = FakeFileDrop();
    await _open(tester, inbox, () => FakeDroppedFile('a.pdf', bytes: _pdf(xml: _ubl('F-7'))), drop: drop);
    await _add(tester, settle: false);
    expect(find.text(en.eInvoiceUploadReading), findsOneWidget);
    expect(tester.widget<OutlinedButton>(_by('inbox-add')).onPressed, isNull);
    drop.drop(DroppedItems([FakeDroppedFile('b.pdf', bytes: _pdf())]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(en.fileDropBusy), findsOneWidget);
    inbox.gate!.complete();
    await tester.pumpAndSettle();
    expect(inbox.uploads, ['a.pdf']);
    expect(_by('inbox-uploading'), findsNothing);
  });

  testWidgets('the rights are asked when the file is there, not when the page was opened', (tester) async {
    final inbox = _Inbox();
    late ProviderContainer container;
    await _open(tester, inbox, () {
      container.read(_rights.notifier).takeAway();
      return FakeDroppedFile('a.pdf', bytes: _pdf());
    });
    container = ProviderScope.containerOf(tester.element(find.byType(EInvoiceInboxSection)));
    await _add(tester);
    expect(inbox.uploads, isEmpty);
    expect(find.text(en.eInvoiceUploadNotAllowed), findsOneWidget);
  });

  testWidgets('an answer that comes after the page shows another business is not said there', (tester) async {
    final inbox = _Inbox()..gate = Completer();
    final business = ValueNotifier('ws');
    addTearDown(business.dispose);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: ValueListenableBuilder(
            valueListenable: business,
            builder: (_, id, _) => EInvoiceInboxSection(key: ValueKey('inbox-of-$id'), workspaceId: id),
          ),
        ),
      ),
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true}),
        ),
        myPermissionsProvider.overrideWithValue(_filer),
        eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        filePickerProvider.overrideWithValue((_) async => FakeDroppedFile('a.pdf', bytes: _pdf(xml: _ubl('F-7')))),
      ],
      size: const Size(390, 2400),
    );
    await tester.pumpAndSettle();
    await _add(tester, settle: false);
    business.value = 'other';
    await tester.pump();
    inbox.gate!.complete();
    await tester.pumpAndSettle();
    expect(inbox.uploads, ['a.pdf']);
    expect(find.byType(SnackBar), findsNothing);
    expect(_by('inbox-uploading'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('while the app is filmed the name of the uploaded file is invented, and the server gets the true one', (tester) async {
    final inbox = _Inbox();
    await _open(tester, inbox, () => FakeDroppedFile('dupre-scan.pdf', bytes: _pdf()), filming: true);
    await _add(tester);
    expect(_by('arrived-demo-upload-1'), findsOneWidget);
    expect(find.textContaining('dupre'), findsNothing);
    expect(inbox.uploads, ['dupre-scan.pdf']);
  });
}
