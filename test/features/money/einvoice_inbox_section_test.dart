// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the supplier inbox on screen: a document waits for a decision,
// a rejection needs its reason and then shows as rejected.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/files/picked_file_limits.dart';
import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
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

void main() {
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
        overrides: [eInvoiceInboxRepositoryProvider.overrideWithValue(repo)],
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
      await _pumpInbox(tester, repo,
          picked: FakeDroppedFile('invoice.xml', bytes: notText), drop: drop);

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
      await _pumpInbox(tester, repo, picked: _Unreadable(), drop: FakeFileDrop());

      await tester.tap(find.byKey(const ValueKey('inbox-add')));
      await tester.pumpAndSettle();
      expect(find.text(en.fileReadRefusedUnreadable), findsOneWidget);
      expect(repo.documents, isEmpty);
    });
  });
}
