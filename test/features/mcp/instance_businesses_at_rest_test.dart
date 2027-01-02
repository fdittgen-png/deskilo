// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator of the server reads what is at rest, puts one business to rest after seeing its name, and wakes it: what is half
// done keeps the button waiting, a copy that arrived has no way to wake it, what the server refuses is said, and a server that
// does not know any of this shows nothing.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/trace/business_rest_refusals.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_businesses_at_rest.dart';
import 'package:deskilo/features/mcp/presentation/widgets/rest_business_form.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/workspace/domain/business_rest.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_number_row.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _resting = '5b1e0c52-8f0a-4f6e-9a35-3d1f0f6a7c11';
const _awake = '0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402';

/// A refusal of the server under [code] with its [reason].
PostgrestException _refused(String code, String reason) =>
    PostgrestException(message: 'no', code: code, details: '{"reason": "$reason"}');

/// A server that refuses the next act with [refusal] and tells the list only to a session with the second factor.
class _Server extends FakeInstanceRepository {
  PostgrestException? refusal;
  bool aal2 = true;
  int reads = 0;

  @override
  Future<List<BusinessAtRest>?> businessesAtRest() async {
    reads++;
    if (!aal2 && resting != null) throw const PostgrestException(message: 'confirm with your second factor first', code: PgCode.raiseException);
    return super.businessesAtRest();
  }

  @override
  Future<void> restBusiness(String id, {required RestReason reason, required String note}) async {
    if (refusal case final refusal?) throw refusal;
    return super.restBusiness(id, reason: reason, note: note);
  }

  @override
  Future<void> wakeBusiness(String id) async {
    if (refusal case final refusal?) throw refusal;
    return super.wakeBusiness(id);
  }

  @override
  Future<String> movePass() async {
    if (refusal case final refusal?) throw refusal;
    return super.movePass();
  }
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the tab on [server]; [filmed]: the app is being recorded.
Future<void> _open(WidgetTester tester, _Server server,
    {Size size = const Size(390, 844), double textScale = 1, bool filmed = false}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(tester, const DiagnosticsScreen(), size: size, overrides: [
    ...standardTestOverrides(
      instance: server,
      secondFactor: FakeSecondFactorRepository(aal2: server.aal2, verifiedTotpId: 'factor'),
    ),
    if (filmed) recordingPrivacyProvider.overrideWithValue(true),
  ]);
  await tester.pumpAndSettle();
  await _tap(tester, 'diagnostics-tab-businesses');
}

/// Opens the form, pastes [number] and asks for the business.
Future<void> _look(WidgetTester tester, String number) async {
  await _tap(tester, 'business-rest-put');
  await tester.enterText(find.byKey(const ValueKey('business-rest-number')), number);
  await _tap(tester, 'business-rest-look');
}

void main() {
  final l10n = AppLocalizationsEn();

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(768, 1024), 1.0), (Size(1440, 900), 1.0), (Size(390, 844), 2.0)]) {
    testWidgets('one business is put to rest and one woken at ${size.width.round()} px, text $scale', (tester) async {
      final server = _Server();
      await _open(tester, server, size: size, textScale: scale);
      expect(find.text('Atelier Nordlicht'), findsOneWidget);
      expect(find.text(l10n.businessRestMoving), findsOneWidget);

      await _look(tester, ' $_awake ');
      expect(find.text('Studio Seeblick'), findsOneWidget);
      expect(find.text(l10n.businessRestWithTest), findsOneWidget);
      await _tap(tester, 'business-rest-reason-other');
      await tester.enterText(find.byKey(const ValueKey('business-rest-note')), 'House is repaired');
      await _tap(tester, 'business-rest-save');
      expect(find.byType(RestBusinessForm), findsNothing);
      final put = server.resting!.last;
      expect((put.id, put.reason, put.note), (_awake, RestReason.other, 'House is repaired'));
      expect(find.byKey(const ValueKey('business-at-rest-$_awake')), findsOneWidget);

      await _tap(tester, 'business-wake-$_resting');
      expect(find.text(l10n.businessRestWakeAsk('Atelier Nordlicht')), findsOneWidget);
      await _tap(tester, 'business-wake-confirm');
      expect([for (final b in server.resting!) b.id], [_awake]);
      expect(find.byKey(const ValueKey('business-at-rest-$_resting')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a server that does not know a business at rest shows no section', (tester) async {
    await _open(tester, _Server()..resting = null);
    expect(find.byKey(const ValueKey('linked-servers')), findsOneWidget);
    expect(find.byKey(const ValueKey('businesses-at-rest')), findsNothing);
    expect(find.text(l10n.businessRestTitle), findsNothing);
  });

  testWidgets('without the second factor the list is not told, and the way to it asks for the code', (tester) async {
    await _open(tester, _Server()..aal2 = false);
    expect(find.text(l10n.businessRestLocked), findsOneWidget);
    expect(find.text('Atelier Nordlicht'), findsNothing);
    await _tap(tester, 'businesses-at-rest-show');
    expect(find.byType(SecondFactorSheet), findsOneWidget);
  });

  testWidgets('leaving the question keeps the business at rest', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _tap(tester, 'business-wake-$_resting');
    await _tap(tester, 'business-wake-cancel');
    expect(server.resting, hasLength(1));
    final answer = showWakeBusiness(tester.element(find.byType(BusinessesAtRestSection)), 'Atelier Nordlicht');
    await tester.pumpAndSettle();
    await _tap(tester, 'business-wake-cancel');
    expect(await answer, isFalse);
  });

  testWidgets('a copy that arrived has no way to wake it but the sentence why', (tester) async {
    final server = _Server()
      ..resting = [
        BusinessAtRest(id: _resting, name: 'Atelier Nordlicht', since: DateTime.utc(2026, 12), reason: RestReason.arrived),
      ];
    await _open(tester, server);
    expect(find.text(l10n.businessRestArrivedWhy), findsOneWidget);
    expect(find.byKey(const ValueKey('business-wake-$_resting')), findsNothing);
  });

  testWidgets('a business this server has let go has no way to wake it but the sentence how', (tester) async {
    final server = _Server()
      ..resting = [
        BusinessAtRest(id: _resting, name: 'Atelier Nordlicht', since: DateTime.utc(2026, 12), reason: RestReason.of('moved_away')),
      ];
    await _open(tester, server);
    expect(find.text(l10n.businessRestMoved), findsOneWidget);
    expect(find.text(l10n.businessRestMovedWhy), findsOneWidget);
    expect(find.byKey(const ValueKey('business-wake-$_resting')), findsNothing);
  });

  testWidgets('a business visitors look at says so, and that waking it takes it away from them', (tester) async {
    final server = _Server()
      ..resting = [BusinessAtRest(id: _resting, name: 'Atelier Nordlicht', since: DateTime.utc(2026, 12), reason: RestReason.of('shown'))];
    await _open(tester, server);
    expect(find.text(l10n.businessRestShown), findsOneWidget);
    expect(find.text(l10n.businessRestShownWhy), findsOneWidget);
    expect(find.byKey(const ValueKey('business-wake-$_resting')), findsOneWidget);
  });

  testWidgets('the pass for the command line is shown with what it does, and only to a session that reads the list', (tester) async {
    await _open(tester, _Server()..aal2 = false);
    expect(find.byKey(const ValueKey('business-move-pass')), findsNothing);
    await _open(tester, _Server());
    await _tap(tester, 'business-move-pass');
    expect(find.byKey(const ValueKey('business-move-pass-text')), findsOneWidget);
    expect(find.text(l10n.businessMovePassText), findsOneWidget);
  });

  test('what the owner is refused for a move has its own sentence', () {
    final said = {
      for (final reason in ['not_owner', 'second_factor', 'place_text', 'other_business', 'same_server', 'place_taken', 'released'])
        businessRestRefusalText(l10n, _refused(DkCode.dkr27, reason)),
    };
    expect(said, hasLength(7));
    expect(said, isNot(contains(null)));
  });

  test('each refused code of a move has its own sentence, and a used one says the day', () {
    final said = {
      for (final (code, reason) in [
        (DkCode.dkr28, 'unknown'), (DkCode.dkr29, 'used'), (DkCode.dkr29, 'taken'), (DkCode.dkr30, 'member_already'), (DkCode.dkr31, 'arrived'),
        (DkCode.dkr32, 'tries'), (DkCode.dkr33, 'no_code'), (DkCode.dkr34, 'paused'), (DkCode.dkr35, 'gone'), (DkCode.dkr35, 'ended'), //
        for (final reason in ['unknown', 'taken', 'replaced', 'expired', 'reason_missing', 'self', 'not_here', 'too_late']) (DkCode.dkr36, reason),
      ])
        businessRestRefusalText(l10n, _refused(code, reason)),
    };
    expect(said, hasLength(18));
    expect(said, isNot(contains(null)));
    const used = PostgrestException(message: 'no', code: DkCode.dkr29, details: '{"reason": "used", "day": "2026-12-04"}');
    expect(businessRestRefusalText(l10n, used), contains('Dec 4, 2026'));
  });

  testWidgets('the pass fits a narrow screen with large text and is gone after closing', (tester) async {
    await _open(tester, _Server(), size: const Size(320, 640), textScale: 2);
    unawaited(showMovePass(tester.element(find.byKey(const ValueKey('businesses-at-rest'))), 'ab12' * 10));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('ab12' * 10), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('business-move-pass-close')));
    await tester.pumpAndSettle();
    expect(find.text('ab12' * 10), findsNothing);
  });

  testWidgets('a refused pass is said and nothing is shown', (tester) async {
    await _open(tester, _Server()..refusal = _refused(DkCode.dkr25, 'busy'));
    await _tap(tester, 'business-move-pass');
    expect(find.text(l10n.refusalRestBusy), findsOneWidget);
    expect(find.byKey(const ValueKey('business-move-pass-shown')), findsNothing);
  });

  testWidgets('what is half done is listed with its number and the button waits', (tester) async {
    final server = _Server()
      ..known = [
        BusinessLook(id: _awake, name: 'Studio Seeblick', hasTestRoom: false, left: [
          for (final kind in RestObstacle.values) (kind: kind, count: 3),
        ]),
      ];
    await _open(tester, server);
    await _look(tester, _awake);
    expect(find.text(l10n.businessRestNoTest), findsOneWidget);
    for (final kind in RestObstacle.values) {
      expect(find.text('• ${restObstacleText(l10n, kind, 3)}'), findsOneWidget, reason: kind.name);
    }
    expect({for (final kind in RestObstacle.values) restObstacleText(l10n, kind, 3)}, hasLength(RestObstacle.values.length));
    await _tap(tester, 'business-rest-save');
    expect(server.resting, hasLength(1));

    server.known = const [BusinessLook(id: _awake, name: 'Studio Seeblick', hasTestRoom: false)];
    await _tap(tester, 'business-rest-look');
    await _tap(tester, 'business-rest-save');
    expect(server.resting, hasLength(2));
  });

  testWidgets('a number nobody has is said, and another number takes the shown business away', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _look(tester, 'Studio Seeblick');
    expect(find.text(l10n.refusalRestUnknown), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('business-rest-number')), _awake);
    await _tap(tester, 'business-rest-look');
    expect(find.text(l10n.refusalRestUnknown), findsNothing);
    expect(find.text('Studio Seeblick'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('business-rest-number')), _resting);
    await tester.pumpAndSettle();
    expect(find.text('Studio Seeblick'), findsNothing);
    await _tap(tester, 'business-rest-save');
    expect(server.resting, hasLength(1));
  });

  testWidgets('a business that rests already is said to rest', (tester) async {
    final server = _Server()..known = const [BusinessLook(id: _resting, name: 'Atelier Nordlicht', hasTestRoom: true)];
    await _open(tester, server);
    await _look(tester, _resting);
    expect(find.text(l10n.businessRestAlready), findsOneWidget);
    await _tap(tester, 'business-rest-save');
    expect(find.byType(RestBusinessForm), findsOneWidget);
  });

  testWidgets('what the server refuses is said, the note typed stays, and it goes the next time', (tester) async {
    final server = _Server()..refusal = _refused(DkCode.dkr25, 'busy');
    await _open(tester, server);
    await _look(tester, _awake);
    await tester.enterText(find.byKey(const ValueKey('business-rest-note')), 'Friday');
    await _tap(tester, 'business-rest-save');
    expect(find.text(l10n.refusalRestBusy), findsOneWidget);
    server.refusal = null;
    await _tap(tester, 'business-rest-save');
    expect(server.resting!.last.note, 'Friday');
  });

  testWidgets('a wake that is refused is said and the list is read again', (tester) async {
    final server = _Server()..refusal = _refused(DkCode.dkr26, 'not_at_rest');
    await _open(tester, server);
    final before = server.reads;
    server.resting = [];
    await _tap(tester, 'business-wake-$_resting');
    await tester.tap(find.byKey(const ValueKey('business-wake-confirm')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(l10n.refusalRestNotAtRest), findsOneWidget);
    await tester.pumpAndSettle();
    expect(server.reads, greaterThan(before));
    expect(find.text(l10n.businessRestEmpty), findsOneWidget);
  });

  testWidgets('while the app is filmed no name and no note of a business is shown', (tester) async {
    await _open(tester, _Server(), filmed: true);
    expect(find.byKey(const ValueKey('business-at-rest-$_resting')), findsOneWidget);
    expect(find.text('Atelier Nordlicht'), findsNothing);
    expect(find.text('Last copy on Friday'), findsNothing);
    await _look(tester, _awake);
    expect(find.byKey(const ValueKey('business-rest-name')), findsOneWidget);
    expect(find.text('Studio Seeblick'), findsNothing);
  });

  testWidgets('the settings of a business show its number to be copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester, const Scaffold(body: BusinessNumberRow(id: _awake)));
    expect(find.text(_awake), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('business-number-copy')));
    await tester.pump();
    expect(copied, _awake);
    await tester.pumpAndSettle();
  });

  test('the answers of the server are read as they are sent', () {
    final entry = BusinessAtRest.fromJson(const {
      'business_id': _resting, 'name': 'A', 'since': '2026-12-01T09:00:00Z', 'reason': 'arrived', 'note': '', 'rights_used': 2,
      'right_last_at': '2026-12-03T15:00:00Z',
    });
    expect((entry.reason, entry.rightsUsed, entry.rightLastAt), (RestReason.arrived, 2, DateTime.utc(2026, 12, 3, 15)));
    final look = BusinessLook.fromJson(const {
      'business_id': _awake, 'name': 'B', 'has_test_room': true, 'left': [{'kind': 'import', 'count': 1}, {'kind': 'new', 'count': 2}],
    });
    expect(look.left, [(kind: RestObstacle.import, count: 1), (kind: RestObstacle.unknown, count: 2)]);
    expect(restReasonText(l10n, RestReason.other), l10n.businessRestOther);
  });
}
