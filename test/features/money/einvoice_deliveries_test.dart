// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Documents the platform handed over reach the inbox when it is opened by somebody who may file them; what is set aside
// or cannot be read stands above it with its reason and its file. On a phone and on a wide screen.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_inbox_repository.dart';
import 'package:deskilo/features/money/data/supabase_purchase_repository.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/inbound_einvoice.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/arrived_einvoices.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_part.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_receipt_line.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

/// The VAT number of the business that receives, and of its supplier.
const _own = 'FR32123456789';
const _supplier = 'FR40303265045';

/// Both rights that filing needs.
const _filer = {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances};

/// A UBL invoice, or a credit note.
String _ubl(String number, {String buyer = _own, bool credit = false, String gross = '120.00'}) {
  final root = credit ? 'CreditNote' : 'Invoice';
  return '<?xml version="1.0" encoding="UTF-8"?><$root><ID>$number</ID><IssueDate>2026-12-01</IssueDate>'
      '<DocumentCurrencyCode>EUR</DocumentCurrencyCode>'
      '<AccountingSupplierParty><Party><PartyTaxScheme><CompanyID>$_supplier</CompanyID></PartyTaxScheme>'
      '<PartyLegalEntity><RegistrationName>Papeterie Dupré</RegistrationName></PartyLegalEntity></Party></AccountingSupplierParty>'
      '<AccountingCustomerParty><Party><PartyTaxScheme><CompanyID>$buyer</CompanyID>'
      '<TaxScheme><ID>VAT</ID></TaxScheme></PartyTaxScheme></Party></AccountingCustomerParty>'
      '<TaxTotal><TaxAmount>20.00</TaxAmount></TaxTotal><LegalMonetaryTotal>'
      '<TaxExclusiveAmount>100.00</TaxExclusiveAmount><TaxInclusiveAmount>$gross</TaxInclusiveAmount>'
      '</LegalMonetaryTotal></$root>';
}

/// A CII invoice.
String _cii(String number) =>
    '<CrossIndustryInvoice><ExchangedDocument><ID>$number</ID><TypeCode>380</TypeCode><IssueDateTime>'
    '<DateTimeString>20261201</DateTimeString></IssueDateTime></ExchangedDocument><SupplyChainTradeTransaction>'
    '<ApplicableHeaderTradeAgreement><SellerTradeParty><Name>Papeterie Dupré</Name><SpecifiedTaxRegistration>'
    '<ID schemeID="VA">$_supplier</ID></SpecifiedTaxRegistration></SellerTradeParty></ApplicableHeaderTradeAgreement>'
    '<ApplicableHeaderTradeSettlement><InvoiceCurrencyCode>EUR</InvoiceCurrencyCode>'
    '<SpecifiedTradeSettlementHeaderMonetarySummation><TaxBasisTotalAmount>100.00</TaxBasisTotalAmount>'
    '<TaxTotalAmount>20.00</TaxTotalAmount><GrandTotalAmount>120.00</GrandTotalAmount>'
    '</SpecifiedTradeSettlementHeaderMonetarySummation></ApplicableHeaderTradeSettlement>'
    '</SupplyChainTradeTransaction></CrossIndustryInvoice>';

/// A waiting XML document.
DemoDelivery _xml(String id, String xml) =>
    DemoDelivery.xml(xml, id: id, arrivedAt: DateTime.utc(2026, 12, 20, 9), fileName: '$id.xml');

/// The inbox of the business; the documents named in [lost] cannot be fetched.
class _Inbox extends FakeEInvoiceInboxRepository {
  _Inbox(List<DemoDelivery> arrived) {
    deliveries.addAll(arrived);
    ownNumbers = () => (vatId: _own, legalId: '');
  }

  final Set<String> lost = {};
  final List<String> fetched = [];

  @override
  Future<EInvoiceDeliveryFile> fetchDeliveryFile(String deliveryId) {
    fetched.add(deliveryId);
    if (lost.contains(deliveryId)) throw StateError('the connection dropped');
    return super.fetchDeliveryFile(deliveryId);
  }

  /// The numbers of the invoices in the inbox.
  Set<String> get numbers => {for (final d in documents) d.number};

  /// How the document [id] stands.
  DemoDelivery at(String id) => deliveries.firstWhere((d) => d.id == id);
}

/// The part of the page under [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// Opens the inbox for a person with [rights]; files that are saved go into [saved], opened links into [links].
Future<void> _open(
  WidgetTester tester,
  _Inbox inbox, {
  double width = 390,
  Set<WorkspacePermission> rights = _filer,
  Map<String, List<int>>? saved,
  List<Uri>? links,
  bool filming = false,
}) async {
  final money = DemoMoney()..einvoiceConfig.addAll(const {'provider': 'fr_pa'});
  await pumpApp(
    tester,
    const Scaffold(body: SingleChildScrollView(child: EInvoiceInboxSection(workspaceId: 'ws'))),
    overrides: [
      ...standardTestOverrides(
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true}),
      ),
      myPermissionsProvider.overrideWithValue(rights),
      eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
      if (filming) recordingPrivacyProvider.overrideWithValue(true),
      if (saved != null)
        typedFileSaverProvider.overrideWithValue(({required Uint8List bytes, required String fileName}) async {
          saved[fileName] = bytes;
          return SavedFile(fileName);
        }),
      if (links != null)
        linkLauncherProvider.overrideWithValue((uri) async {
          links.add(uri);
          return true;
        }),
    ],
    size: Size(width, 2400),
  );
  await tester.pumpAndSettle();
}

/// Presses what is under [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_by(key));
  await tester.tap(_by(key));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px what waits is in the inbox once it is open, without a tap', (tester) async {
      final inbox = _Inbox([
        _xml('ubl', _ubl('U-1')),
        _xml('cii', _cii('C-1')),
        _xml('credit', _ubl('N-1', credit: true)),
        DemoDelivery(
          id: 'pdf', arrivedAt: DateTime.utc(2026, 12, 20), fileName: 'facture.pdf', kind: DeliveryFileKind.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70]), sourceXml: _cii('P-1'),
        ),
      ]);
      await _open(tester, inbox, width: width);
      expect(inbox.numbers, {'U-1', 'C-1', 'N-1', 'P-1'});
      expect(inbox.documents.firstWhere((d) => d.number == 'N-1').isCreditNote, isTrue);
      expect(find.text('Papeterie Dupré · P-1'), findsOneWidget);
      expect(_by('arrived-einvoices'), findsNothing);
      expect(inbox.documents.map((d) => d.status).toSet(), {InboxStatus.received}, reason: 'nothing is decided on arrival');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${width.toInt()} px another company, already here and unreadable stand above with reason and file', (tester) async {
      final inbox = _Inbox([
        _xml('first', _ubl('U-1')),
        _xml('again', _ubl('U-1').replaceFirst('2026-12-01', '2026-12-02')),
        _xml('foreign', _ubl('X-1', buyer: 'FR83404833048')),
        _xml('totals', _ubl('T-1', gross: '125.00')),
        _xml('broken', '<Invoice><ID>'),
      ]);
      final saved = <String, List<int>>{};
      await _open(tester, inbox, width: width, saved: saved);
      expect(inbox.numbers, {'U-1'});
      expect(find.textContaining('Already here'), findsOneWidget);
      expect(find.textContaining('Addressed to another company'), findsOneWidget);
      expect(find.textContaining('The totals do not add up'), findsOneWidget);
      expect(find.textContaining('The file is damaged'), findsOneWidget);
      expect(_by('arrived-all-the-same-broken'), findsNothing);
      await _press(tester, 'arrived-save-broken');
      expect(utf8.decode(saved['received-invoice-2026-12-20-broken.xml']!), '<Invoice><ID>');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one that fails stops neither the one before nor the one after, and is tried at the next opening', (tester) async {
    final inbox = _Inbox([_xml('a', _ubl('A-1')), _xml('b', _ubl('B-1')), _xml('c', _ubl('C-1'))])..lost.add('b');
    await _open(tester, inbox);
    expect(inbox.numbers, {'A-1', 'C-1'});
    expect(inbox.at('b').state, DeliveryState.waiting);
    expect(find.textContaining('Not read yet'), findsOneWidget);
    expect(inbox.fetched, ['a', 'b', 'c'], reason: 'once per opening');

    inbox.lost.clear();
    await tester.pumpWidget(const SizedBox());
    await _open(tester, inbox);
    expect(inbox.numbers, {'A-1', 'B-1', 'C-1'});
    expect(_by('arrived-einvoices'), findsNothing);
  });

  for (final (named, kind, ending) in const [
    ('rechnung.exe', DeliveryFileKind.xml, 'xml'),
    ('rechnung.xml', DeliveryFileKind.pdf, 'pdf'),
    (r'..\..\start/..//run.pdf', DeliveryFileKind.xml, 'xml'),
    ('', DeliveryFileKind.pdf, 'pdf'),
    ('rechnung.html', DeliveryFileKind.other, 'bin'),
  ]) {
    testWidgets('an original of the kind ${kind.name} that came as "$named" is saved under our name', (tester) async {
      final inbox = _Inbox([
        DemoDelivery(
          id: '7f3a21c0-1111-4222-8333-444455556666', arrivedAt: DateTime.utc(2026, 12, 20, 9), fileName: named,
          kind: kind, bytes: Uint8List.fromList([1, 2, 3]), state: DeliveryState.unreadable, reason: DeliveryReason.noData,
        ),
      ]);
      final saved = <String, List<int>>{};
      await _open(tester, inbox, saved: saved);
      await _press(tester, 'arrived-save-7f3a21c0-1111-4222-8333-444455556666');
      expect(saved, {'received-invoice-2026-12-20-7f3a21c0.$ending': [1, 2, 3]});
    });
  }

  testWidgets('while the app is filmed neither the saved file nor the message shows the name the sender chose', (tester) async {
    final inbox = _Inbox([
      DemoDelivery.xml('<Invoice><ID>', id: 'd1', arrivedAt: DateTime.utc(2026, 12, 20, 9), fileName: 'dupre.xml'),
    ]);
    final saved = <String, List<int>>{};
    await _open(tester, inbox, saved: saved, filming: true);
    await _press(tester, 'arrived-save-d1');
    expect(saved.keys, ['received-invoice-2026-12-20-d1.xml']);
    expect(find.textContaining('received-invoice-2026-12-20-d1.xml'), findsOneWidget);
    expect(find.textContaining('dupre'), findsNothing);
  });

  testWidgets('filed all the same only after a question', (tester) async {
    final inbox = _Inbox([_xml('foreign', _ubl('X-1', buyer: 'FR83404833048'))]);
    await _open(tester, inbox);
    await _press(tester, 'arrived-all-the-same-foreign');
    expect(find.byType(ArrivedAllTheSameDialog), findsOneWidget);
    await _press(tester, 'arrived-all-the-same-cancel');
    expect(inbox.documents, isEmpty);
    await _press(tester, 'arrived-all-the-same-foreign');
    await _press(tester, 'arrived-all-the-same-confirm');
    expect(inbox.numbers, {'X-1'});
    expect(find.text('The invoice is in your inbox.'), findsOneWidget);
    expect(find.text('Papeterie Dupré · X-1'), findsOneWidget);
    expect(_by('arrived-einvoices'), findsNothing);
  });

  testWidgets('a filing all the same that fails says so, and the document stays set aside', (tester) async {
    final inbox = _Inbox([_xml('foreign', _ubl('X-1', buyer: 'FR83404833048'))]);
    await _open(tester, inbox);
    inbox.lost.add('foreign');
    await _press(tester, 'arrived-all-the-same-foreign');
    await _press(tester, 'arrived-all-the-same-confirm');
    expect(find.text('The invoice could not be filed. Try again.'), findsOneWidget);
    expect(inbox.at('foreign').state, DeliveryState.setAside);
    expect(_by('arrived-all-the-same-foreign'), findsOneWidget);
  });

  for (final right in _filer) {
    testWidgets('with ${right.name} alone nothing is tried', (tester) async {
      final inbox = _Inbox([_xml('a', _ubl('A-1'))]);
      await _open(tester, inbox, rights: {right});
      expect(inbox.fetched, isEmpty);
      expect(inbox.at('a').state, DeliveryState.waiting);
      expect(
        find.descendant(of: _by('arrived-einvoices'), matching: find.textContaining('Someone who approves expenses')),
        findsOneWidget,
      );
    });
  }

  testWidgets('rejecting one that arrived says to refuse it on the platform too; an upload does not', (tester) async {
    final inbox = _Inbox([_xml('a', _ubl('A-1'))]);
    await inbox.ingest('ws', _ubl('H-1'), parseInboundEInvoice(_ubl('H-1')));
    final byHand = inbox.documents.single.id;
    final links = <Uri>[];
    await _open(tester, inbox, links: links);
    final arrived = inbox.documents.firstWhere((d) => d.number == 'A-1').id;
    await _press(tester, 'inbox-reject-$byHand');
    expect(_by('reject-on-platform'), findsNothing);
    await _press(tester, 'inbox-reject-cancel');
    await _press(tester, 'inbox-reject-$arrived');
    expect(find.text('Your supplier learns this only on your platform. Refuse it there too.'), findsOneWidget);
    await _press(tester, 'reject-on-platform-open');
    expect(links.single.host, 'www.superpdp.tech');
  });

  for (final (rights, count) in const [(_filer, 2), ({WorkspacePermission.viewFinances}, 0)]) {
    test('"What needs you" counts $count of one waiting, one set aside and one unreadable for ${rights.length} rights', () async {
      final inbox = _Inbox([
        _xml('a', _ubl('A-1')),
        _xml('b', _ubl('B-1'))..state = DeliveryState.setAside,
        _xml('c', _ubl('C-1'))..state = DeliveryState.unreadable,
      ]);
      final container = ProviderContainer(
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          enabledFeaturesSyncProvider.overrideWithValue(const {
            WorkspaceFeature.invoicing,
            WorkspaceFeature.einvoiceCustomerDelivery,
          }),
          myPermissionsProvider.overrideWithValue({...rights, WorkspacePermission.manageIntegrations}),
          testReadyWorkspaceContext(),
          eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        ],
      );
      addTearDown(container.dispose);
      container.listen(attentionProvider, (_, _) {});
      final lines = await container.read(attentionProvider.future);
      expect(lines.where((l) => l.source == 'eInvoiceInbox').fold(0, (n, l) => n + l.count), count);
      expect(inbox.fetched, isEmpty, reason: 'counting opens nothing');
    });
  }

  for (final (connected, lines) in const [(false, 1), (true, 0)]) {
    testWidgets('above the inbox a French business ${connected ? 'with' : 'without'} a platform reads $lines line of its duty', (tester) async {
      final money = DemoMoney();
      if (connected) money.einvoiceConfig['provider'] = 'fr_pa';
      final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true});
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR');
      await pumpApp(
        tester,
        const Scaffold(body: SingleChildScrollView(child: EInvoiceInboxPart())),
        overrides: [
          ...standardTestOverrides(money: money, workspace: workspace),
          eInvoiceInboxRepositoryProvider.overrideWithValue(_Inbox([])),
        ],
        size: const Size(390, 1200),
      );
      await tester.pumpAndSettle();
      expect(_by('einvoice-inbox'), findsOneWidget);
      expect(_by('receiving-duty-line'), findsNWidgets(lines));
    });
  }

  test('every reason has its own sentence', () {
    final l10n = AppLocalizationsEn();
    final said = {for (final r in DeliveryReason.values) deliveryReasonText(l10n, r)};
    expect(said, hasLength(DeliveryReason.values.length));
  });

  test('an upload that is here already, and one whose totals differ, are said in words', () {
    final l10n = AppLocalizationsEn();
    registerMoneyRefusals();
    String? words(String detail) => FeatureRefusals.wordsFor(l10n, DkCode.dki16, detail);
    expect(words('already_here'), l10n.refusalInboxAlreadyHere);
    expect(words('totals_differ'), l10n.eInvoiceArrivedTotalsDiffer);
  });

  for (final (name, acknowledgement, key, words) in [
    ('took', {'status': 'Ok'}, 'einvoice-taken-by-platform', 'no answer from the customer yet'),
    (
      'refused',
      {'status': 'Error', 'reasons': [{'item': '', 'reasonCode': 'R1', 'reasonMessage': 'Numéro absent'}]},
      'einvoice-platform-refused',
      'Numéro absent',
    ),
  ]) {
    testWidgets('a sent invoice the platform $name', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: EInvoiceReceiptLine(
            transmission: InvoiceTransmission(
              invoiceId: 'i1',
              status: EInvoiceSubmissionStatus.accepted,
              sentAt: DateTime.utc(2026, 12, 20),
              receipt: {'acknowledgement': acknowledgement},
            ),
            workspaceId: 'ws',
            canAsk: false,
          ),
        ),
        overrides: standardTestOverrides(),
      );
      await tester.pumpAndSettle();
      expect(_by(key), findsOneWidget);
      expect(find.textContaining(words), findsOneWidget);
    });
  }

  test('what goes to the server: the buyer numbers, the parser reason, and the person\'s own decision', () async {
    final sent = <(String, Object?)>[];
    final client = SupabaseClient(
      'https://backend.example.test',
      'key',
      httpClient: MockClient((request) async {
        sent.add((request.url.pathSegments.last, jsonDecode(request.body)));
        final answer = request.url.path.endsWith('einvoice_delivery_file_v1')
            ? '{"file_name":"a.xml","file_type":"xml","content_base64":"PEk+\\nPC9JPg==","source_xml":null}'
            : '{"state":"set_aside","reason":"other_company","inbox_id":null}';
        return http.Response(answer, 200, headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    addTearDown(client.dispose);
    final inbox = SupabaseEInvoiceInboxRepository(client, SupabasePurchaseRepository(client));
    final file = await inbox.fetchDeliveryFile('d1');
    expect((utf8.decode(file.bytes!), file.isPdf), ('<I></I>', false));
    final outcome = await inbox.fileDelivery('d1', parseInboundEInvoice(_ubl('U-1')), allTheSame: true);
    expect(outcome, (state: DeliveryState.setAside, reason: DeliveryReason.otherCompany));
    await inbox.markDeliveryUnreadable('d1', DeliveryReason.ofProblem(InboundEInvoiceProblem.tooManyDecimals));
    expect(sent.map((s) => s.$1), [
      'einvoice_delivery_file_v1', 'einvoice_delivery_file_into_inbox_v1', 'einvoice_delivery_unreadable_v1',
    ]);
    expect(sent[1].$2, containsPair('p_parsed', containsPair('buyer_vat_id', _own)));
    expect(sent[1].$2, allOf(containsPair('p_syntax', 'ubl'), containsPair('p_all_the_same', true)));
    expect(sent[2].$2, {'p_delivery_id': 'd1', 'p_reason': 'too_many_decimals'});
  });
}
