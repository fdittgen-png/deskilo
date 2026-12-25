// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The inbox of received invoices while the app is being filmed: its pages show invented senders, and a purchase made of
// a received invoice or linked to it carries the true one.
import 'dart:io';

import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_link_inbox.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';
import 'purchase_bill_form_kit.dart';

/// The words of the received invoices no page may show while the app is filmed.
const _true = ['Vraie', 'Inconnu', 'R-2026-0012', 'R-77', 'F-5', 'told Marie'];

/// The inbox, offering one filed expense whose note names somebody and keeping what an invoice was matched with.
class _Inbox extends FakeEInvoiceInboxRepository {
  /// The matches made: document and expense.
  final matched = <(String, String)>[];

  @override
  Future<List<InboxCandidate>> candidates(String documentId) async => const [
    InboxCandidate(eventId: 'e1', filedOn: '2026-12-02', category: 'Office', note: 'told Marie', amountCents: 125000),
  ];

  @override
  Future<void> match(String documentId, String eventId) async => matched.add((documentId, eventId));
}

/// A business with one supplier and three received invoices: one linked to it, one that only bears its name, and one of
/// a sender nobody knows, refused with a reason.
typedef _Business = ({_Inbox inbox, FakePurchaseRepository purchases, FakeSupplierRepository suppliers, String supplier});

/// Builds the business of a test.
Future<_Business> _business() async {
  final suppliers = FakeSupplierRepository();
  final id = await suppliers.save('ws', const SupplierDraft(name: 'Papeterie Vraie'));
  // the supplier is a member as well: the invented name is the one of the member's page
  suppliers.partyMembers[id] = 'member-7';
  final purchases = FakePurchaseRepository();
  final inbox = _Inbox()
    ..evidenceOf = ((document) => purchases.inboxEvidence[document])
    ..documents.addAll([
      _received('linked', 'R-2026-0012', 'PAPETERIE VRAIE SARL', supplierId: id),
      _received('named', 'R-77', 'Papeterie  vraie'),
      _received('unknown', 'F-5', 'Inconnu SA').copyWith(status: InboxStatus.rejected, rejectReason: 'told Marie'),
    ]);
  return (inbox: inbox, purchases: purchases, suppliers: suppliers, supplier: id);
}

/// A received invoice of [sender].
InboxDocument _received(String id, String number, String sender, {String? supplierId}) => InboxDocument(
  id: id,
  number: number,
  issueDate: '2026-12-01',
  dueDate: '2026-12-31',
  currency: 'EUR',
  supplierName: sender,
  grossCents: 125000,
  netCents: 104167,
  taxCents: 20833,
  status: InboxStatus.received,
  supplierId: supplierId,
);

/// Opens [page] over the business [b], filmed unless [filming] says otherwise; [picked] is the file a person picks.
Future<void> _open(
  WidgetTester tester,
  _Business b,
  Widget page, {
  FakeDroppedFile? picked,
  RecordingOverride? filming,
}) async {
  await pumpApp(
    tester,
    Scaffold(body: page),
    size: const Size(1200, 1600),
    overrides: [
      (filming ?? recordingSwitch(start: true)).override,
      eInvoiceInboxRepositoryProvider.overrideWithValue(b.inbox),
      purchaseRepositoryProvider.overrideWithValue(b.purchases),
      supplierRepositoryProvider.overrideWithValue(b.suppliers),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.purchases,
        WorkspaceFeature.einvoiceCustomerDelivery,
      }),
      // somebody who works with the inbox: adds, matches, rejects, and makes purchases of what came
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.managePurchases,
        WorkspacePermission.approveExpenses,
        WorkspacePermission.viewFinances,
      }),
      filePickerProvider.overrideWithValue((_) async => picked),
      ...FakeFileDrop().overrides(),
    ],
  );
  await _settle(tester);
}

/// The inbox as the settings show it.
const _section = SingleChildScrollView(child: EInvoiceInboxSection(workspaceId: 'ws'));

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Taps what has [key] and lets the page answer.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// Checks that none of [words] is on the page.
void _expectNone(List<String> words) {
  for (final word in words) {
    expect(find.textContaining(RegExp(RegExp.escape(word), caseSensitive: false)), findsNothing, reason: word);
  }
}

void main() {
  /// The name the supplier's own page shows.
  final supplierShown = recordingName('member-7', 'Papeterie Vraie');

  testWidgets('the inbox shows a sender under the name of its supplier page and no true word', (tester) async {
    final b = await _business();
    await _open(tester, b, _section);

    _expectNone(_true);
    expect(find.text('$supplierShown · ${recordingReference('R-2026-0012')}'), findsOneWidget);
    expect(find.text('$supplierShown · ${recordingReference('R-77')}'), findsOneWidget);
    expect(find.textContaining(recordingReference('told Marie')), findsOneWidget);
  });

  testWidgets('the filed expenses offered for an invoice hide their notes, and the match is made', (tester) async {
    final b = await _business();
    await _open(tester, b, _section);

    await _tap(tester, 'inbox-match-linked');
    expect(find.textContaining('Office'), findsOneWidget);
    _expectNone(_true);
    await _tap(tester, 'inbox-candidate-e1');
    expect(b.inbox.matched, [('linked', 'e1')]);
  });

  testWidgets('a file that is received is kept as sent and announced with an invented sender', (tester) async {
    final b = await _business();
    final bytes = File('test/features/money/goldens/exports/invoice_ubl.xml').readAsBytesSync();
    await _open(tester, b, _section, picked: FakeDroppedFile('invoice.xml', bytes: bytes));

    await _tap(tester, 'inbox-add');
    final kept = b.inbox.documents.first;
    expect(b.inbox.documents, hasLength(4));
    expect(String.fromCharCodes(bytes), contains('>${kept.number}<'));
    expect(find.byType(SnackBar), findsOneWidget);
    _expectNone([..._true, kept.number, kept.supplierName]);
  });

  testWidgets('a purchase drafted while filming carries the true invoice', (tester) async {
    final b = await _business();
    await _open(tester, b, _section);

    await _tap(tester, 'inbox-draft-linked');
    expect(find.byKey(const ValueKey('einvoice-draft-gross')), findsOneWidget);
    _expectNone(_true);
    await _tap(tester, 'einvoice-draft-create');

    final draft = b.purchases.documents.single;
    expect(draft.summary.reference, 'R-2026-0012');
    expect(draft.summary.supplierId, b.supplier);
    expect(draft.dueOn, DateTime(2026, 12, 31));
    expect((draft.lines.single.grossCents, draft.lines.single.netCents), (125000, 104167));
    expect(draft.sources.single.id, 'linked');
    expect(b.purchases.inboxEvidence.keys, ['linked']);
    _expectNone(_true);
  });

  testWidgets('a draft open when filming starts hides the sender at once and carries the true invoice', (tester) async {
    final b = await _business();
    final filming = recordingSwitch();
    await _open(tester, b, _section, filming: filming);
    await _tap(tester, 'inbox-draft-linked');
    expect(find.textContaining('R-2026-0012'), findsWidgets);

    ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    ).read(filming.filming.notifier).turn(on: true);
    await tester.pump();
    _expectNone(_true);
    await _settle(tester);
    _expectNone(_true);

    await _tap(tester, 'einvoice-draft-create');
    final draft = b.purchases.documents.single;
    expect((draft.summary.reference, draft.summary.supplierId), ('R-2026-0012', b.supplier));
    expect(b.purchases.inboxEvidence.keys, ['linked']);
  });

  testWidgets('a purchase is linked to the true invoice picked under an invented sender', (tester) async {
    final b = await _business();
    final purchase = await b.purchases.saveDraft('ws', 'r1', oneLineBill(grossCents: 125000, supplierId: b.supplier));
    final detail = await b.purchases.fetchDetail('ws', purchase);
    await _open(
      tester,
      b,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showLinkInboxDialog(context, 'ws', detail),
          child: const Text('open'),
        ),
      ),
    );

    await _tap(tester, 'open');
    expect(find.text(supplierShown), findsNWidgets(2));
    _expectNone(_true);
    await _tap(tester, 'purchase-link-inbox-named');
    expect(b.purchases.inboxEvidence, {'named': purchase});
  });
}
