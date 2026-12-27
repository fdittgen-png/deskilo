// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466, #4454 — Settings › Devices on a phone and on a desk:
// - a board's readable code typed is read and the board shown; a typo is refused in words until the code is changed;
//   a typed code connects nothing (its QR is asked for);
// - where there is no camera the page says so and typing still works;
// - the business's boards are listed; the owner approves a waiting board after the fingerprint dialog and removes one;
//   someone else is offered neither;
// - a board's QR scanned shows the board; the owner picks a till and is given a code, valid once, and withdraws it;
//   a QR of an older firmware asks for the new firmware;
// - a refusal of the server is said in words.
import 'package:deskilo/core/demo/data/demo_till_board.dart';
import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart' show appFormatProvider;
import 'package:deskilo/core/i18n/format_prefs.dart' show ClockPref, TimeZoneMode;
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/scan/front_camera.dart';
import 'package:deskilo/core/scan/qr_scan_widget.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_layout_port.dart';
import 'package:deskilo/features/money/presentation/screens/devices_screen.dart';
import 'package:deskilo/features/money/presentation/screens/till_board_list.dart' show tillBoardFailureText;
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();
const _qr = demoTillBoardQr;

/// #4906 -- a few frames after a scan: the found board and its card are built (no pumpAndSettle, its budget only falls).
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
final _olderQr = demoTillBoardQr.substring(0, demoTillBoardQr.indexOf('&h='));

/// The server as the page sees it: boards to list, the commands it was given, and a refusal to answer with.
class _Boards implements TillBoardPort {
  _Boards(this.list);

  final List<TillBoard> list;
  final calls = <String>[];
  TillBoardRefusal? refuse;

  Future<void> _maybeRefuse() async {
    if (refuse case final r?) throw TillBoardRefused(r);
  }

  @override
  Future<List<TillBoard>> boards(String workspaceId) async => list;

  @override
  Future<TillBoardCode> code(String workspaceId, String tillId, DeviceCode scanned) async {
    await _maybeRefuse();
    calls.add('code $tillId ${scanned.id} ${scanned.secretHash}');
    return TillBoardCode(id: 'c1', code: 'K7M2-9QXR-4TNB', expiresAt: DateTime.utc(2026, 11, 27, 18, 5));
  }

  @override
  Future<bool> cancelCode(String codeId) async {
    calls.add('cancel $codeId');
    return true;
  }

  @override
  Future<void> approve(String boardId, String fingerprint) async {
    await _maybeRefuse();
    calls.add('approve $boardId $fingerprint');
  }

  @override
  Future<bool> revoke(String boardId) async {
    calls.add('revoke $boardId');
    return true;
  }

  @override
  Future<bool> setPurpose(String boardId, TillBoardPurpose purpose, {String? itemId}) async {
    await _maybeRefuse();
    calls.add('purpose $boardId ${purpose.wire} $itemId');
    return true;
  }

  @override
  Future<bool> setPlace(String boardId, TillBoardPlace place) async {
    await _maybeRefuse();
    calls.add('place $boardId ${place.kind} ${place.id}');
    return true;
  }

  @override
  Future<bool> setKiosk(String boardId, TillBoardPlace level) async {
    await _maybeRefuse();
    calls.add('kiosk $boardId ${level.id}');
    return true;
  }

  @override
  Future<List<TillBoard>> cashierBoards(String workspaceId) async => list;

  @override
  Future<DateTime> authorize(String boardId) async {
    calls.add('authorize $boardId');
    return DateTime.utc(2026, 11, 27, 18, 30);
  }

  @override
  Future<bool> endLease(String leaseId) async {
    calls.add('end $leaseId');
    return true;
  }
}

/// #4452 -- the till's published layout, and nothing else of the layout store.
class _Published implements TillLayoutPort {
  _Published(this.layout);

  final TillLayout? layout;

  @override
  Future<TillLayout?> published(String workspaceId, String tillId) async => tillId == 't1' ? layout : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TillLayout _pages(int n) => TillLayout(
  name: 'Front counter',
  pages: [
    for (var p = 0; p < n; p++)
      TillPage(name: 'P$p', grids: const {TillLayoutSize.tablet: TillGrid(cols: 2, rows: 2, cells: [TillCell(kindWire: 'basket', col: 0, row: 0)])}),
  ],
);

const _waiting = TillBoard(
  id: 'b1',
  tillId: 't1',
  tillName: 'Front counter',
  deviceId: '22222222-2222-4222-8222-222222222222',
  profile: BoardProfile.e32r40t,
  fingerprint: 'CD34-EF56',
  firmware: '1.0.3',
  status: TillBoardStatus.pendingApproval,
);

Future<_Boards> _pump(
  WidgetTester tester,
  Size size, {
  bool owner = true,
  bool camera = false,
  List<TillBoard> boards = const [],
  ValueChanged<ValueChanged<String>>? onCamera,
  TillLayout? published,
  List<Override> extra = const [],
  bool connect = false,
  String? open,
}) async {
  final port = _Boards([...boards]);
  await pumpApp(
    tester,
    DevicesScreen(cameraAvailable: camera, workspaceId: 'ws-1', owner: owner),
    size: size,
    overrides: [
      ...extra,
      tillBoardPortProvider.overrideWithValue(port),
      pairingWaitsStoreProvider.overrideWithValue(InMemoryPairingWaitsStore()),
      recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore()),
      tillLayoutPortProvider.overrideWithValue(_Published(published)),
      servicesProvider.overrideWith(
        (ref) async => const [
          ServiceItem(id: 'tea', workspaceId: 'ws-1', name: 'Tea', priceCents: 300, active: true),
          ServiceItem(id: 'cup', workspaceId: 'ws-1', name: 'Cup', priceCents: 900, active: true, sellable: false),
        ],
      ),
      planPlacesOfTest(
        planOf(const [
          (PlaceKind.level, 'l1', 'Ground', null),
          (PlaceKind.office, 'o1', 'Open space', (kind: 'level', id: 'l1')),
          (PlaceKind.desk, 'd1', 'D1', (kind: 'office', id: 'o1')),
          (PlaceKind.seat, 's1', 'Window seat', (kind: 'desk', id: 'd1')),
        ]),
      ),
      tillDrawerProvider('ws-1').overrideWith(
        (ref) async => const [
          DrawerTill(id: 't1', name: 'Front counter', active: true),
          DrawerTill(id: 't2', name: 'Old counter', active: false),
        ],
      ),
      if (camera) ...[
        frontCameraStoreProvider.overrideWithValue(InMemoryFrontCameraStore()),
        qrScanWidgetBuilderProvider.overrideWithValue(({required onCode, bool front = true}) {
          onCamera?.call(onCode);
          return const SizedBox(key: ValueKey('fake-camera'));
        }),
      ],
    ],
  );
  await tester.pumpAndSettle();
  // #4689 -- connecting is a task, and a board's details are its record: opened as a person opens them
  if (connect) await _tap(tester, const ValueKey('device-pairing-connect-open'));
  if (open != null) await _openBoard(tester, open);
  return port;
}

/// #4689 -- opens the record of the board whose short id is [shortId]: beside the table at the desk, the page on a phone.
Future<void> _openBoard(WidgetTester tester, String shortId) async {
  if (find.byKey(const ValueKey('device-board-back')).evaluate().isNotEmpty) {
    await _tap(tester, const ValueKey('device-board-back'));
  }
  await _tap(tester, ValueKey('device-board-row-$shortId'));
}

Finder get _codeField =>
    find.descendant(of: find.byKey(const ValueKey('device-pairing-code')), matching: find.byType(EditableText));

Future<void> _type(WidgetTester tester, String code) async {
  await tester.enterText(_codeField, code);
  await tester.pump();
  await tester.ensureVisible(find.byKey(const ValueKey('device-pairing-check')));
  await tester.tap(find.byKey(const ValueKey('device-pairing-check')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  test('#4455 a code for another till, refused while the board keeps a payment, is said in words', () {
    expect(tillBoardFailureText(_l10n, const TillBoardRefused(TillBoardRefusal.pending)), _l10n.devicePairingPendingRefused);
  });

  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets("the board's typed code shows the board; a typo is refused in words until the code is changed", (tester) async {
        await _pump(tester, size, connect: true);
        expect(find.text(_l10n.devicePairingNone), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-no-camera')), findsOneWidget, reason: 'no camera: said, and typing still works');

        await _type(tester, '3DNGP-UN9GC');
        expect(find.text(_l10n.devicePairingRefusedCheck), findsOneWidget, reason: 'two symbols swapped');
        expect(find.byKey(const ValueKey('device-pairing-found')), findsNothing);

        await tester.enterText(_codeField, '3DNGP-UN9C');
        await tester.pumpAndSettle();
        expect(find.text(_l10n.devicePairingRefusedCheck), findsNothing, reason: 'the refusal goes once the code is changed');

        await _type(tester, '3dngp un9cg');
        expect(find.byKey(const ValueKey('device-pairing-found')), findsOneWidget);
        expect(find.text(_l10n.devicePairingBoard('11111111', 'ideaspark ST7789')), findsOneWidget);
        expect(find.text(_l10n.devicePairingFingerprint('AB')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-scan-to-connect')), findsOneWidget, reason: 'a typed code names no id');
        expect(find.byKey(const ValueKey('device-pairing-get-code')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a code with a letter a board never shows, or too short, is refused for that', (tester) async {
        await _pump(tester, size, connect: true);
        await _type(tester, '3DNGO-UN9CG');
        expect(find.text(_l10n.devicePairingRefusedAlphabet), findsOneWidget);
        await _type(tester, '3DNGP');
        expect(find.text(_l10n.devicePairingRefusedLength), findsOneWidget);
      });

      testWidgets("the business's boards are listed; the owner approves a waiting one after the fingerprint, and removes one",
          (tester) async {
        final port = await _pump(tester, size, boards: [_waiting]);
        expect(find.byKey(const ValueKey('device-pairing-none')), findsNothing);
        expect(find.text(_l10n.devicePairingBoard('22222222', 'LCDwiki E32R40T')), findsOneWidget, reason: 'its row');
        await _openBoard(tester, '22222222');
        expect(find.text(_l10n.devicePairingTill('Front counter')), findsOneWidget);
        expect(find.text(_l10n.devicePairingStatusPending), findsWidgets, reason: 'in its record (and its row at the desk)');

        await _tap(tester, const ValueKey('device-board-approve-22222222'));
        expect(find.text(_l10n.devicePairingApproveBody('CD34-EF56')), findsOneWidget, reason: 'the fingerprint to compare');
        await _tap(tester, const ValueKey('device-board-confirm'));
        expect(port.calls, ['approve b1 CD34-EF56']);

        await _tap(tester, const ValueKey('device-board-revoke-22222222'));
        expect(find.text(_l10n.devicePairingRevokeBody), findsOneWidget);
        await _tap(tester, const ValueKey('device-board-confirm'));
        expect(port.calls.last, 'revoke b1');
      });

      testWidgets("#4455 a board that keeps a payment says so, and Remove names it before it is confirmed", (tester) async {
        final keeps = TillBoard(
          id: 'b2',
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: '33333333-3333-4333-8333-333333333333',
          profile: BoardProfile.e32r40t,
          fingerprint: 'EF56-AB12',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
          pending: TillBoardPending(
            requestId: '00000000-0000-4000-8000-000000000701',
            receiptId: 'd3e0c4a1-0000-4000-8000-000000000801',
            amountMinor: '1250',
            currency: 'EUR',
            since: DateTime.utc(2026, 12, 3, 9, 15),
          ),
        );
        final port = await _pump(tester, size, boards: [keeps], open: '33333333');
        expect(find.byKey(const ValueKey('device-board-pending-33333333')), findsOneWidget);
        await _tap(tester, const ValueKey('device-board-revoke-33333333'));
        final body = tester.widget<Text>(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('D3E0C4A1')));
        expect(body.data, contains('D3E0C4A1'), reason: 'the receipt it keeps is named before the board is removed');
        await _tap(tester, const ValueKey('device-board-confirm'));
        expect(port.calls.last, 'revoke b2', reason: 'a board that keeps a payment stays removable');
      });

      testWidgets("#4455 a board's card says when the server last heard from it, or that it never did, and its firmware", (tester) async {
        TillBoard board(String id, String device, DateTime? seen, String firmware) => TillBoard(
          id: id,
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: device,
          profile: BoardProfile.e32r40t,
          fingerprint: 'EF56-AB12',
          firmware: firmware,
          status: TillBoardStatus.paired,
          lastSeen: seen,
        );
        await _pump(tester, size, boards: [
          board('b3', '44444444-4444-4444-8444-444444444444', DateTime.utc(2026, 12, 3, 9, 15), '1.0.4'),
          board('b4', '55555555-5555-4555-8555-555555555555', null, ''),
        ]);
        String text(String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;
        await _openBoard(tester, '44444444');
        expect(text('device-board-contact-44444444'), startsWith(_l10n.devicePairingLastContact('').trim()));
        expect(text('device-board-contact-44444444'), contains('2026'), reason: 'a time with its date, never a claim that it is online');
        expect(find.text(_l10n.devicePairingFirmware('1.0.4')), findsOneWidget);
        await _openBoard(tester, '55555555');
        expect(text('device-board-contact-55555555'), _l10n.devicePairingNoContact);
        expect(find.textContaining(RegExp('online', caseSensitive: false)), findsNothing);
      });

      // #4688 -- a board stands in the business: a reader on their device's clock still reads its times at the business's
      testWidgets("a board's last contact reads at the business's clock, whichever clock the reader prefers", (tester) async {
        WorkspaceTime.install('Europe/Paris');
        addTearDown(WorkspaceTime.reset);
        await _pump(
          tester,
          size,
          boards: [
            TillBoard(
              id: 'b5',
              tillId: 't1',
              tillName: 'Front counter',
              deviceId: '66666666-6666-4666-8666-666666666666',
              profile: BoardProfile.e32r40t,
              fingerprint: 'EF56-AB12',
              firmware: '1.0.3',
              status: TillBoardStatus.paired,
              lastSeen: DateTime.utc(2026, 12, 3, 9, 15),
            ),
          ],
          extra: [
            appFormatProvider.overrideWithValue(
              const AppFormat(locale: 'en', currencyCode: 'EUR', clock: ClockPref.h24, timeZoneMode: TimeZoneMode.device),
            ),
          ],
          open: '66666666',
        );
        final text = tester.widget<Text>(find.byKey(const ValueKey('device-board-contact-66666666'))).data!;
        expect(text, contains('10:15'), reason: '09:15 UTC is 10:15 in Paris in December');
      });

      // #4689 -- at the desk a board's record stands beside the table; on a phone it is the page, and Back leads to the table
      testWidgets("a board opened from the table: its record beside the row at the desk, the page on a phone", (tester) async {
        await _pump(tester, size, boards: [_waiting], open: '22222222');
        final desk = size.width >= 1024;
        expect(find.byKey(const ValueKey('device-connected-22222222')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-board-row-22222222')), desk ? findsOneWidget : findsNothing);
        expect(find.byKey(const ValueKey('device-board-back')), desk ? findsNothing : findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-connect-open')), desk ? findsOneWidget : findsNothing,
            reason: 'connecting is offered beside the table, not over a record shown as the page');
      });

      testWidgets("a refusal of the server is said in words", (tester) async {
        final port = await _pump(tester, size, boards: [_waiting], open: '22222222');
        port.refuse = TillBoardRefusal.notAllowed;
        await _tap(tester, const ValueKey('device-board-approve-22222222'));
        await _tap(tester, const ValueKey('device-board-confirm'));
        expect(find.text(_l10n.devicePairingNotOwner), findsOneWidget);
      });

      testWidgets('someone who is not the owner sees the boards and is offered no action', (tester) async {
        await _pump(tester, size, owner: false, boards: [_waiting], open: '22222222');
        expect(find.text(_l10n.devicePairingStatusPending), findsWidgets);
        expect(find.byKey(const ValueKey('device-board-approve-22222222')), findsNothing);
        expect(find.byKey(const ValueKey('device-board-revoke-22222222')), findsNothing);
      });

      testWidgets("#4452 a board whose till's layout is larger than a board draws says so; one that fits says nothing", (tester) async {
        await _pump(tester, size, boards: [_waiting], published: _pages(7), open: '22222222');
        expect(find.text(_l10n.devicePairingLayoutOver(6, 24)), findsOneWidget);
      });

      testWidgets("#4455 a board's card previews its till's layout: keys it runs, and what it greys out and why", (tester) async {
        const layout = TillLayout(
          name: 'Front counter',
          pages: [
            TillPage(
              name: 'Sale',
              grids: {
                TillLayoutSize.tablet: TillGrid(
                  cols: 4,
                  rows: 2,
                  cells: [
                    TillCell(kindWire: 'item_key', col: 0, row: 0, params: {'item_id': 'tea'}),
                    TillCell(kindWire: 'item_key', col: 1, row: 0, params: {'item_id': 'gone'}),
                    TillCell(kindWire: 'item_key', col: 3, row: 0, params: {'item_id': 'cup'}),
                    TillCell(kindWire: 'function_key', col: 2, row: 0, params: {'function': 'pay_card'}),
                  ],
                ),
              },
            ),
          ],
        );
        await _pump(tester, size, boards: [_waiting], published: layout, open: '22222222');
        await _tap(tester, const ValueKey('device-board-preview-22222222'));
        expect(find.text(_l10n.devicePairingPreviewTitle('Front counter')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-board-preview-page-0')), findsOneWidget);
        expect(find.text('Tea'), findsOneWidget, reason: 'an item key named by its item');
        expect(find.text(_l10n.devicePairingPreviewAppOnly(_l10n.tillLayoutFnCard)), findsOneWidget);
        // an item gone and an item kept but off sale: both greyed out, as the board's catalogue leaves them out
        expect(find.text(_l10n.devicePairingPreviewGone(2)), findsOneWidget);
      });

      testWidgets('#4455 a till with no published layout: the board makes its keys from the items', (tester) async {
        await _pump(tester, size, boards: [_waiting], owner: false, open: '22222222');
        await _tap(tester, const ValueKey('device-board-preview-22222222'));
        expect(find.text(_l10n.devicePairingPreviewNone), findsOneWidget);
      });

      testWidgets('#4452 a layout a board draws whole is not mentioned', (tester) async {
        await _pump(tester, size, boards: [_waiting], published: _pages(6), open: '22222222');
        expect(find.byKey(const ValueKey('device-board-layout-over-22222222')), findsNothing);
      });

      testWidgets("a board's QR scanned: the owner picks a till, is given a code once, and withdraws it", (tester) async {
        late ValueChanged<String> emit;
        final port = await _pump(tester, size, camera: true, onCamera: (e) => emit = e, connect: true);
        emit(_qr);
        await tester.pumpAndSettle();
        expect(find.text(_l10n.devicePairingFingerprint('AB12-CD34')), findsOneWidget);
        final getCode = tester.widget<FilledButton>(find.byKey(const ValueKey('device-pairing-get-code')));
        expect(getCode.onPressed, isNull, reason: 'no code before a till is chosen');
        expect(find.byKey(const ValueKey('device-pairing-preview')), findsNothing, reason: 'no preview before a till is chosen');

        await _tap(tester, const ValueKey('device-pairing-till'));
        expect(find.text('Old counter'), findsNothing, reason: 'an inactive till takes no board');
        await tester.tap(find.text('Front counter').last);
        await tester.pumpAndSettle();
        // #4455 -- what the board will draw of the chosen till, before it is connected
        await _tap(tester, const ValueKey('device-pairing-preview'));
        expect(find.text(_l10n.devicePairingPreviewNone), findsOneWidget);
        await _tap(tester, const ValueKey('till-board-preview-close'));
        await _tap(tester, const ValueKey('device-pairing-get-code'));
        expect(port.calls, ['code t1 11111111-1111-4111-8111-111111111111 ab12cd34${'0' * 56}']);
        expect(find.text(_l10n.devicePairingCode('K7M2-9QXR-4TNB')), findsOneWidget);

        await _tap(tester, const ValueKey('device-pairing-withdraw'));
        expect(port.calls.last, 'cancel c1');
        expect(find.byKey(const ValueKey('device-pairing-code-given')), findsNothing);
      });

      testWidgets('#4734 a board without a touchscreen is connected by pressing Connect: no code is shown to type', (tester) async {
        late ValueChanged<String> emit;
        await _pump(tester, size, camera: true, onCamera: (e) => emit = e, connect: true);
        emit('$_qr&n=0123456789abcdef0123456789abcdef');
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _tap(tester, const ValueKey('device-pairing-till'));
        await tester.tap(find.text('Front counter').last);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.widgetWithText(FilledButton, _l10n.mcpConsentApprove), findsOneWidget, reason: 'the button reads Connect');
        await _tap(tester, const ValueKey('device-pairing-get-code'));
        expect(find.byKey(const ValueKey('device-pairing-connects-itself')), findsOneWidget);
        expect(find.text(_l10n.devicePairingCode('K7M2-9QXR-4TNB')), findsNothing, reason: 'nothing is typed on such a board');
        // #5124 -- it is waited for, within this device's waits: the wait ends before the test does
        expect(find.byKey(const ValueKey('device-pairing-claim-waiting')), findsOneWidget);
        await tester.pump(const Duration(minutes: 3));
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-claim-timedOut')), findsOneWidget);
      });

      testWidgets('#4472 the owner makes a board the price tag of a sellable item; a tag names its item', (tester) async {
        const paired = TillBoard(
          id: 'b3',
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: '44444444-4444-4444-8444-444444444444',
          profile: BoardProfile.ideaspark,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
        );
        final port = await _pump(tester, size, boards: [paired], open: '44444444');
        expect(find.byKey(const ValueKey('device-board-purpose-line-44444444')), findsNothing, reason: 'a till names no item');

        await _tap(tester, const ValueKey('device-board-purpose-44444444'));
        await _tap(tester, const ValueKey('device-board-purpose-tag'));
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(find.text(_l10n.devicePairingPurposeItemRequired), findsOneWidget, reason: 'a tag shows an item');
        expect(port.calls, isEmpty);

        await _tap(tester, const ValueKey('device-board-purpose-item'));
        expect(find.text('Cup'), findsNothing, reason: 'an item off sale is not offered');
        await tester.tap(find.text('Tea').last);
        await tester.pumpAndSettle();
        port.refuse = TillBoardRefusal.item;
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(find.text(_l10n.devicePairingItemRefused), findsOneWidget, reason: "the server's refusal, in words");

        port.refuse = null;
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(port.calls, ['purpose b3 price_tag tea']);
        expect(find.byKey(const ValueKey('device-board-purpose-save')), findsNothing, reason: 'saved: the sheet closes');
      });

      testWidgets('#4473 the owner makes a board the seat display of a place on the plan; it names its place', (tester) async {
        const paired = TillBoard(
          id: 'b6',
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: '77777777-7777-4777-8777-777777777777',
          profile: BoardProfile.ideaspark,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
        );
        final port = await _pump(tester, size, boards: [paired], open: '77777777');
        await _tap(tester, const ValueKey('device-board-purpose-77777777'));
        await _tap(tester, const ValueKey('device-board-purpose-seat'));
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(find.text(_l10n.devicePairingPurposePlaceRequired), findsOneWidget, reason: 'a seat display shows a place');
        expect(port.calls, isEmpty);

        await _tap(tester, const ValueKey('device-board-purpose-place'));
        await _tap(tester, const ValueKey('place-fold-o1'));
        await _tap(tester, const ValueKey('place-fold-d1'));
        await _tap(tester, const ValueKey('device-board-purpose-place-seat-s1'));
        expect(find.text('Ground › Open space › D1 › Window seat'), findsOneWidget);
        port.refuse = TillBoardRefusal.place;
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(find.text(_l10n.devicePairingPlaceRefused), findsOneWidget, reason: "the server's refusal, in words");

        port.refuse = null;
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(port.calls, ['place b6 seat s1']);
      });

      testWidgets('#4761 the owner makes a board the kiosk of a level; only levels are offered, and it names its level', (tester) async {
        const paired = TillBoard(
          id: 'b9',
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: '12121212-1212-4212-8212-121212121212',
          profile: BoardProfile.crowpanelP4,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
        );
        final port = await _pump(tester, size, boards: [paired], open: '12121212');
        await _tap(tester, const ValueKey('device-board-purpose-12121212'));
        await _tap(tester, const ValueKey('device-board-purpose-kiosk'));
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(find.text(_l10n.devicePairingPurposeLevelRequired), findsOneWidget, reason: 'a kiosk shows a level');
        expect(port.calls, isEmpty);

        await _tap(tester, const ValueKey('device-board-purpose-level'));
        expect(find.text('Open space'), findsNothing, reason: 'a room is not a level');
        await _tap(tester, const ValueKey('device-board-purpose-level-level-l1'));
        await _tap(tester, const ValueKey('device-board-purpose-save'));
        expect(port.calls, ['kiosk b9 l1']);
      });

      testWidgets('#4761 a kiosk says which level it shows, or that none is chosen yet', (tester) async {
        TillBoard kiosk(String id, String device, TillBoardPlace? level) => TillBoard(
          id: id,
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: device,
          profile: BoardProfile.crowpanelP4,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
          purpose: TillBoardPurpose.kiosk,
          place: level,
        );
        await _pump(tester, size, boards: [
          kiosk('b10', '13131313-1313-4313-8313-131313131313', const TillBoardPlace(kind: 'level', id: 'l1', label: 'Ground')),
          kiosk('b11', '14141414-1414-4414-8414-141414141414', null),
        ]);
        await _openBoard(tester, '13131313');
        expect(find.text(_l10n.devicePairingKioskOf('Ground')), findsOneWidget);
        await _openBoard(tester, '14141414');
        expect(find.text(_l10n.devicePairingKioskNoLevel), findsOneWidget);
      });

      testWidgets('#4473 a seat display says which place it shows, or that none is chosen yet', (tester) async {
        TillBoard seat(String id, String device, TillBoardPlace? place) => TillBoard(
          id: id,
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: device,
          profile: BoardProfile.ideaspark,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
          purpose: TillBoardPurpose.seatDisplay,
          place: place,
        );
        await _pump(tester, size, boards: [
          seat('b7', '88888888-8888-4888-8888-888888888888', const TillBoardPlace(kind: 'seat', id: 's1', label: 'Window seat')),
          seat('b8', '99999999-9999-4999-8999-999999999999', null),
        ]);
        await _openBoard(tester, '88888888');
        expect(find.text(_l10n.devicePairingSeatOf('Window seat')), findsOneWidget);
        await _openBoard(tester, '99999999');
        expect(find.text(_l10n.devicePairingSeatNoPlace), findsOneWidget);
      });

      testWidgets('#4472 a price tag says which item it shows, or that none is chosen yet', (tester) async {
        TillBoard tag(String id, String device, String? item) => TillBoard(
          id: id,
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: device,
          profile: BoardProfile.ideaspark,
          fingerprint: 'AB12-CD34',
          firmware: '1.0.4',
          status: TillBoardStatus.paired,
          purpose: TillBoardPurpose.priceTag,
          tagItemId: item == null ? null : 'tea',
          tagItemName: item,
        );
        await _pump(tester, size, boards: [
          tag('b4', '55555555-5555-4555-8555-555555555555', 'Tea'),
          tag('b5', '66666666-6666-4666-8666-666666666666', null),
        ]);
        await _openBoard(tester, '55555555');
        expect(find.text(_l10n.devicePairingPriceTagOf('Tea')), findsOneWidget);
        await _openBoard(tester, '66666666');
        expect(find.text(_l10n.devicePairingPriceTagNoItem), findsOneWidget);
      });

      testWidgets("an older firmware's QR shows the board and asks for the new firmware", (tester) async {
        late ValueChanged<String> emit;
        await _pump(tester, size, camera: true, onCamera: (e) => emit = e, connect: true);
        emit(_olderQr);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('device-pairing-needs-firmware')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-get-code')), findsNothing);
      });

      testWidgets('#4906 a board that connects over USB through the app is named and says how; #5124 a device that hosts '
          'no board gives it no code and names the device to use', (tester) async {
        late ValueChanged<String> emit;
        await _pump(tester, size, camera: true, onCamera: (e) => emit = e, connect: true);
        emit(_qr.replaceFirst('board=ideaspark_st7789_v1', 'board=elecrow_p4_101_v1'));
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-found')), findsOneWidget, reason: 'the board is named');
        expect(find.text(_l10n.devicePairingUsbHost), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-stop-otherDevice')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-till')), findsNothing, reason: 'checked on its own device only');
      });

      testWidgets('#4906 a typed code of a board without Wi-Fi says how it reaches the business, and to scan its QR', (tester) async {
        await _pump(tester, size, camera: true, connect: true);
        await tester.enterText(find.byKey(const ValueKey('device-pairing-code')), 'F64EW-ENKJF');
        await tester.tap(find.byKey(const ValueKey('device-pairing-check')));
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-found')), findsOneWidget, reason: 'the board is named');
        expect(find.byKey(const ValueKey('device-pairing-usb-host')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-scan-to-connect')), findsOneWidget, reason: 'its QR connects it');
      });

      testWidgets('#4906 a board set up from the app says nothing about USB, and gets its code', (tester) async {
        late ValueChanged<String> emit;
        await _pump(tester, size, camera: true, onCamera: (e) => emit = e, connect: true);
        emit(_qr);
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-network-by-usb')), findsNothing);
        expect(find.byKey(const ValueKey('device-pairing-usb-host')), findsNothing);
        expect(find.byKey(const ValueKey('device-pairing-till')), findsOneWidget);
      });
    });
  }
}
