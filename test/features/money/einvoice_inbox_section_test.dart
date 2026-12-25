// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the supplier inbox on screen: a document waits for a decision,
// a rejection needs its reason and then shows as rejected.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/files/picked_file_limits.dart';
import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_purchase_draft_dialog.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';

/// A picked file whose bytes the device does not hand over.
class _Unreadable extends FakeDroppedFile {
  _Unreadable() : super('invoice.xml');

  @override
  Future<Uint8List> readAsBytes() async => throw StateError('not handed over');
}

/// A picked file that says whether its bytes were asked for.
class _Counted extends FakeDroppedFile {
  _Counted(int size) : super('invoice.xml', bytes: Uint8List(size));

  bool read = false;

  @override
  Future<Uint8List> readAsBytes() {
    read = true;
    return super.readAsBytes();
  }
}

/// The settings with the inbox's limit at [maxBytes].
SettingsSet _limit(int maxBytes) {
  final d = SettingDefinition(
    key: PickedFileKind.supplierEInvoice.settingKey,
    type: SettingType.integer,
    defaultValue: PickedFileKind.supplierEInvoice.fallback,
    min: 65536,
    max: 52428800,
    unit: 'bytes',
    group: 'billing',
    scopes: {SettingScope.platform},
  );
  return SettingsSet({d.key: d}, {d.key: maxBytes});
}

/// Somebody who may decide on the invoices: both rights, and e-invoicing on.
final _decides = [
  enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.einvoiceCustomerDelivery}),
  myPermissionsProvider.overrideWithValue(const {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances}),
];

Future<void> _pumpInbox(
  WidgetTester tester,
  FakeEInvoiceInboxRepository repo, {
  required XFile picked,
  required FakeFileDrop drop,
  SettingsSet? settings,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        eInvoiceInboxRepositoryProvider.overrideWithValue(repo),
        ..._decides,
        if (settings != null) activeSettingsProvider.overrideWithValue(settings),
        filePickerProvider.overrideWithValue((_) async => picked),
        ...drop.overrides(),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: EInvoiceInboxSection(workspaceId: 'ws'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A purchase store whose first link is lost on the way.
class _LinkLostOnce extends FakePurchaseRepository {
  var _lost = false;

  @override
  Future<void> linkInboxDocument(
    String workspaceId,
    String purchaseId, {
    required int revision,
    required String documentId,
    required String requestId,
  }) async {
    if (!_lost) {
      _lost = true;
      throw StateError('the connection dropped');
    }
    return super.linkInboxDocument(
      workspaceId,
      purchaseId,
      revision: revision,
      documentId: documentId,
      requestId: requestId,
    );
  }
}

/// #5207 -- the invoice of the issue: R-2026-0012, 1,250.00 gross.
InboxDocument _invoice({String? supplierId}) => InboxDocument(
  id: 'd1',
  number: 'R-2026-0012',
  issueDate: '2026-12-01',
  dueDate: '2026-12-31',
  currency: 'EUR',
  supplierName: 'Bureau Plus',
  grossCents: 125000,
  netCents: 104167,
  taxCents: 20833,
  status: InboxStatus.received,
  supplierId: supplierId,
);

/// The inbox with purchases on and managePurchases held; the inbox reads
/// its evidence from [purchases] unless [stale].
Future<void> _pumpDrafts(
  WidgetTester tester, {
  required FakeEInvoiceInboxRepository inbox,
  required FakePurchaseRepository purchases,
  required FakeSupplierRepository suppliers,
  bool stale = false,
}) async {
  if (!stale) inbox.evidenceOf = (id) => purchases.inboxEvidence[id];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        purchaseRepositoryProvider.overrideWithValue(purchases),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.purchases,
        }),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.managePurchases,
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: EInvoiceInboxSection(workspaceId: 'ws'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _create(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('einvoice-draft-create')));
  await tester.pumpAndSettle();
}

void main() {
  group('#5207 a received invoice becomes the purchase draft', () {
    final en = AppLocalizationsEn();

    testWidgets('one invoice of 1,250.00 becomes one draft, linked as its '
        'evidence, and the act is no longer offered', (tester) async {
      final suppliers = FakeSupplierRepository();
      final supplier = await suppliers.save(
        'ws',
        const SupplierDraft(name: 'Bureau Plus'),
      );
      final inbox = FakeEInvoiceInboxRepository()
        ..documents.add(_invoice(supplierId: supplier));
      final purchases = FakePurchaseRepository();
      await _pumpDrafts(
        tester,
        inbox: inbox,
        purchases: purchases,
        suppliers: suppliers,
      );

      await tester.tap(find.byKey(const ValueKey('inbox-draft-d1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('einvoice-draft-named')), findsNothing);
      await _create(tester);

      final draft = purchases.documents.single;
      expect(draft.summary.kind, PurchaseKind.bill);
      expect(draft.summary.state, PurchaseState.draft);
      expect(draft.summary.supplierId, supplier);
      expect(draft.summary.reference, 'R-2026-0012');
      expect(draft.summary.currency, 'EUR');
      expect(draft.summary.originalDate, DateTime(2026, 12)); // the 1st
      expect(draft.dueOn, DateTime(2026, 12, 31));
      final line = draft.lines.single;
      expect(line.grossCents, 125000);
      expect(line.netCents, 104167);
      expect(line.taxCents, 20833);
      expect(draft.sources.single.fromInbox, isTrue);
      expect(draft.sources.single.id, 'd1');
      expect(find.text(en.eInvoiceDraftCreated('R-2026-0012')), findsOneWidget);
      expect(find.byKey(const ValueKey('inbox-draft-d1')), findsNothing);
      expect(
        find.textContaining(en.eInvoiceInboxStatusDrafted),
        findsOneWidget,
      );
    });

    testWidgets('no supplier was linked: refused until one is chosen, the '
        "file's name shown", (tester) async {
      final suppliers = FakeSupplierRepository();
      final supplier = await suppliers.save(
        'ws',
        const SupplierDraft(name: 'Bureau Plus SARL'),
      );
      final inbox = FakeEInvoiceInboxRepository()..documents.add(_invoice());
      final purchases = FakePurchaseRepository();
      await _pumpDrafts(
        tester,
        inbox: inbox,
        purchases: purchases,
        suppliers: suppliers,
      );

      await tester.tap(find.byKey(const ValueKey('inbox-draft-d1')));
      await tester.pumpAndSettle();
      expect(find.text(en.eInvoiceDraftNamed('Bureau Plus')), findsOneWidget);
      await _create(tester);
      expect(
        find.text(en.eInvoiceDraftSupplierUnmapped('Bureau Plus')),
        findsOneWidget,
      );
      expect(purchases.documents, isEmpty);

      await tester.tap(find.byKey(const ValueKey('einvoice-draft-supplier')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bureau Plus SARL').last);
      await tester.pumpAndSettle();
      await _create(tester);
      expect(purchases.documents.single.summary.supplierId, supplier);
      expect(
        purchases.inboxEvidence['d1'],
        purchases.documents.single.summary.id,
      );
    });

    testWidgets('an invoice already the evidence of another purchase is '
        'refused with a sentence, nothing saved', (tester) async {
      final suppliers = FakeSupplierRepository();
      final supplier = await suppliers.save(
        'ws',
        const SupplierDraft(name: 'Bureau Plus'),
      );
      final inbox = FakeEInvoiceInboxRepository()
        ..documents.add(_invoice(supplierId: supplier));
      // Linked elsewhere since the inbox was read.
      final purchases = FakePurchaseRepository()
        ..inboxEvidence['d1'] = 'another-purchase';
      await _pumpDrafts(
        tester,
        inbox: inbox,
        purchases: purchases,
        suppliers: suppliers,
        stale: true,
      );

      await tester.tap(find.byKey(const ValueKey('inbox-draft-d1')));
      await tester.pumpAndSettle();
      await _create(tester);
      expect(find.text(en.eInvoiceDraftAlreadyLinked), findsOneWidget);
      expect(purchases.documents, isEmpty);
    });

    testWidgets('a link lost on the way is retried: one draft, linked once', (
      tester,
    ) async {
      final suppliers = FakeSupplierRepository();
      final supplier = await suppliers.save(
        'ws',
        const SupplierDraft(name: 'Bureau Plus'),
      );
      final inbox = FakeEInvoiceInboxRepository()
        ..documents.add(_invoice(supplierId: supplier));
      final purchases = _LinkLostOnce();
      await _pumpDrafts(
        tester,
        inbox: inbox,
        purchases: purchases,
        suppliers: suppliers,
      );

      await tester.tap(find.byKey(const ValueKey('inbox-draft-d1')));
      await tester.pumpAndSettle();
      await _create(tester);
      expect(find.text(en.eInvoiceDraftFailed), findsOneWidget);
      expect(purchases.inboxEvidence, isEmpty);

      await _create(tester);
      expect(purchases.documents, hasLength(1));
      expect(purchases.documents.single.sources, hasLength(1));
      expect(
        purchases.inboxEvidence['d1'],
        purchases.documents.single.summary.id,
      );
      expect(find.byKey(const ValueKey('inbox-draft-d1')), findsNothing);
    });

    testWidgets('Cancel closes the draft with nothing saved', (tester) async {
      final purchases = FakePurchaseRepository();
      bool? answer;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            purchaseRepositoryProvider.overrideWithValue(purchases),
            supplierRepositoryProvider.overrideWithValue(
              FakeSupplierRepository(),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    answer = await showInvoicePurchaseDraftDialog(
                      context,
                      'ws',
                      _invoice(),
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(en.eInvoiceDraftTitle('R-2026-0012')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('einvoice-draft-cancel')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(answer, isFalse);
      expect(purchases.documents, isEmpty);
    });

    testWidgets('without purchases the act is not offered', (tester) async {
      final repo = FakeEInvoiceInboxRepository()..documents.add(_invoice());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eInvoiceInboxRepositoryProvider.overrideWithValue(repo),
            enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.einvoiceCustomerDelivery}),
            myPermissionsProvider.overrideWithValue(const {
              WorkspacePermission.managePurchases,
              WorkspacePermission.approveExpenses,
              WorkspacePermission.viewFinances,
            }),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: EInvoiceInboxSection(workspaceId: 'ws')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inbox-match-d1')), findsOneWidget);
      expect(find.byKey(const ValueKey('inbox-draft-d1')), findsNothing);
    });
  });

  testWidgets('a received document is rejected with a reason', (tester) async {
    final repo = FakeEInvoiceInboxRepository()
      ..documents.add(
        const InboxDocument(
          id: 'd1',
          number: 'F-9',
          issueDate: '2026-09-01',
          currency: 'EUR',
          supplierName: 'ACME',
          grossCents: 12000,
          status: InboxStatus.received,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [eInvoiceInboxRepositoryProvider.overrideWithValue(repo), ..._decides],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: EInvoiceInboxSection(workspaceId: 'ws'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ACME · F-9'), findsOneWidget);
    expect(find.byKey(const ValueKey('inbox-match-d1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('inbox-reject-d1')));
    await tester.pumpAndSettle();
    // No reason: nothing is decided.
    await tester.tap(find.byKey(const ValueKey('inbox-reject-confirm')));
    await tester.pumpAndSettle();
    expect(repo.documents.single.status, InboxStatus.received);

    await tester.tap(find.byKey(const ValueKey('inbox-reject-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('inbox-reject-reason')),
      'not ours',
    );
    await tester.tap(find.byKey(const ValueKey('inbox-reject-confirm')));
    await tester.pumpAndSettle();
    expect(repo.documents.single.status, InboxStatus.rejected);
    expect(find.byKey(const ValueKey('inbox-match-d1')), findsNothing);
    expect(find.textContaining('not ours'), findsOneWidget);
  });

  // #5145 — a file that cannot be read is said on the page and changes
  // nothing, picked or dropped alike.
  group('a supplier file that cannot be read', () {
    final en = AppLocalizationsEn();
    final notText = Uint8List.fromList([0x3c, 0xff, 0xfe, 0x00]);

    testWidgets('bytes that are not UTF-8 are refused with a sentence, '
        'picked or dropped', (tester) async {
      final repo = FakeEInvoiceInboxRepository();
      final drop = FakeFileDrop();
      await _pumpInbox(
        tester,
        repo,
        picked: FakeDroppedFile('invoice.xml', bytes: notText),
        drop: drop,
      );

      await tester.tap(find.byKey(const ValueKey('inbox-add')));
      await tester.pumpAndSettle();
      expect(find.text(en.fileReadRefusedNotText), findsOneWidget);
      expect(repo.documents, isEmpty);

      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      drop.drop(DroppedItems([FakeDroppedFile('invoice.xml', bytes: notText)]));
      await tester.pumpAndSettle();
      expect(find.text(en.fileReadRefusedNotText), findsOneWidget);
      expect(repo.documents, isEmpty);
    });

    testWidgets('a file over the configured limit is refused unread with '
        'its sentence; a higher limit reads it', (tester) async {
      final repo = FakeEInvoiceInboxRepository();
      final over = _Counted(65537);
      await _pumpInbox(tester, repo,
          picked: over, drop: FakeFileDrop(), settings: _limit(65536));
      await tester.tap(find.byKey(const ValueKey('inbox-add')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(en.fileReadRefusedTooLarge), findsOneWidget);
      expect(over.read, isFalse);
      expect(repo.documents, isEmpty);

      final under = _Counted(65537);
      await tester.pumpWidget(const SizedBox());
      await _pumpInbox(tester, repo,
          picked: under, drop: FakeFileDrop(), settings: _limit(131072));
      await tester.tap(find.byKey(const ValueKey('inbox-add')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(under.read, isTrue);
      expect(find.text(en.fileReadRefusedTooLarge), findsNothing);
    });

    testWidgets('a file the device does not hand over is said and changes '
        'nothing', (tester) async {
      final repo = FakeEInvoiceInboxRepository();
      await _pumpInbox(
        tester,
        repo,
        picked: _Unreadable(),
        drop: FakeFileDrop(),
      );

      await tester.tap(find.byKey(const ValueKey('inbox-add')));
      await tester.pumpAndSettle();
      expect(find.text(en.fileReadRefusedUnreadable), findsOneWidget);
      expect(repo.documents, isEmpty);
    });
  });
}
