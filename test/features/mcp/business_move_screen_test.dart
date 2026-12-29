// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner lets a business move to another server: only the owner sees it, the new server has to answer as the one of the pasted
// line before anything is sent, the yes goes out as it was shown, what the server refuses is said in its words, and the code for the
// new server is shown, copied and kept nowhere else.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connection_outcome.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/mcp/presentation/business_move_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/business_move_form.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_move_row.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _business = '0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402';
const _release = 'k7rm2-q9xwt-4hz8n-c3vbe-p6ydu';
const _address = 'https://new-server.example.com';

/// A refusal of the server with its [reason].
PostgrestException _refused(String reason) =>
    PostgrestException(message: 'no', code: DkCode.dkr27, details: '{"reason": "$reason"}');

/// A server that counts what it is asked, and refuses with [refusal].
class _Server extends FakeBusinessMoveRepository {
  _Server() : super(now: () => DateTime.utc(2026, 12, 29));

  final sent = <Map<String, Object>>[];
  Object? refusal;
  Object? readFailure;
  int reads = 0;

  @override
  Future<BusinessMove> move(String workspaceId) async {
    reads++;
    if (readFailure case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    return super.move(workspaceId);
  }

  @override
  Future<void> agree(String workspaceId, NewServerPlace place) async {
    sent.add(place.line);
    if (refusal case final refusal?) Error.throwWithStackTrace(refusal, StackTrace.current);
    return super.agree(workspaceId, place);
  }
}

/// The member who looks at the page.
Member _member({required bool owner}) => Member(
  id: 'm-1',
  workspaceId: 'w-1',
  userId: 'u-1',
  isAdmin: true,
  isOwner: owner,
  status: MemberStatus.active,
);

/// Opens the page on [server]; [answers]: the installation id the new server tells, or what it fails with.
Future<List<BackendEndpoint>> _open(
  WidgetTester tester,
  _Server server, {
  bool owner = true,
  Object answers = demoNewServer,
  bool aal2 = true,
  Size size = const Size(390, 844),
  double? textScale,
  Locale? locale,
}) async {
  final asked = <BackendEndpoint>[];
  await pumpApp(tester, const BusinessMoveScreen(), size: size, textScale: textScale, locale: locale, overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server, secondFactor: FakeSecondFactorRepository(aal2: aal2, verifiedTotpId: 'factor')),
    myMemberProvider.overrideWith((ref) async => _member(owner: owner)),
    installationAtProvider.overrideWithValue((endpoint) async {
      asked.add(endpoint);
      return answers is String ? answers : Error.throwWithStackTrace(answers, StackTrace.current);
    }),
  ]);
  await tester.pumpAndSettle();
  return asked;
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the form, pastes [line] and has its server checked.
Future<void> _check(WidgetTester tester, String line) async {
  await _tap(tester, 'business-move-enter');
  await tester.enterText(find.byKey(const ValueKey('business-move-line')), line);
  await tester.pumpAndSettle();
  await _tap(tester, 'business-move-check');
}

/// Whether the button of the yes can be pressed.
bool _mayAgree(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const ValueKey('business-move-agree'))).onPressed != null;

/// A move this server has let go.
BusinessMove _gone() => BusinessMove(
  agreedAt: DateTime.utc(2026, 12, 20),
  name: 'Nordlicht Server',
  address: _address,
  country: 'DE',
  releasedAt: DateTime.utc(2026, 12, 28),
  release: _release,
);

void main() {
  final l10n = AppLocalizationsEn();
  final line = demoPlaceLine(_business);

  testWidgets('the owner sees what nobody agreed to; an administrator is told that it is the owner\'s', (tester) async {
    await _open(tester, _Server());
    expect(find.text(l10n.businessMoveNothing), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final server = _Server();
    await _open(tester, server, owner: false);
    expect(find.text(l10n.refusalMoveNotOwner), findsOneWidget);
    expect(find.byKey(const ValueKey('business-move-enter')), findsNothing);
    expect(server.reads, 0);
  });

  for (final (owner, on) in const [(true, true), (false, true), (true, false)]) {
    testWidgets('the way there in the settings: owner $owner, function on $on', (tester) async {
      await pumpApp(tester, const Scaffold(body: BusinessMoveRow()), overrides: [
        ...standardTestOverrides(),
        myMemberProvider.overrideWith((ref) async => _member(owner: owner)),
        enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
      ]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('business-move-row')), owner && on ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('the yes goes out as it was shown, and the page says to whom and since when', (tester) async {
    final server = _Server();
    final asked = await _open(tester, server);
    await _check(tester, '  $line\n');
    expect([for (final e in asked) (e.url, e.key)], [(_address, 'sb_publishable_demo0new0server0only000')]);
    for (final text in ['Nordlicht Server', _address, l10n.businessMoveStandsIn('Germany'), l10n.businessMoveMeansWhole,
        l10n.businessMoveMeansEnd, l10n.businessMoveMeansBack]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(server.sent, isEmpty);

    await _tap(tester, 'business-move-agree');
    expect(server.sent, [jsonDecode(line)]);
    expect(find.byType(BusinessMoveForm), findsNothing);
    final said = tester.widget<Text>(find.byKey(const ValueKey('business-move-agreed'))).data!;
    expect(said, allOf(contains('Nordlicht Server'), contains(_address), contains('2026')));
    expect(find.text(l10n.businessMoveOther), findsOneWidget);
  });

  testWidgets('without the second factor nothing is sent', (tester) async {
    final server = _Server();
    await _open(tester, server, aal2: false);
    await _check(tester, line);
    await tester.tap(find.byKey(const ValueKey('business-move-agree')));
    // the button turns while the code is asked for, so the page never settles
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SecondFactorSheet), findsOneWidget);
    expect(server.sent, isEmpty);
  });

  for (final (what, answers, said) in [
    ('another installation', '11111111-2222-4333-8444-555555555555', l10n.businessMoveOtherServer(_address)),
    ('no answer', ConnectionFailure(_address, ConnectionFailureReason.unavailable), l10n.businessMoveNoAnswer(_address)),
  ]) {
    testWidgets('$what at the address stops before the own server is asked', (tester) async {
      final server = _Server();
      await _open(tester, server, answers: answers);
      await _check(tester, line);
      expect(find.text(said), findsOneWidget);
      expect(_mayAgree(tester), isFalse);
      expect(find.byKey(const ValueKey('business-move-server')), findsNothing);
      expect(server.sent, isEmpty);
    });
  }

  for (final (what, text, said) in [
    ('half a line', line.substring(0, line.length ~/ 2), l10n.refusalMovePlaceText),
    ('an address without https', line.replaceFirst('https:', 'http:'), l10n.businessMoveNoHttps),
    ('a secret key', line.replaceFirst('sb_publishable_', 'sb_secret_'), l10n.refusalMovePlaceText),
  ]) {
    testWidgets('$what asks no server at all', (tester) async {
      final asked = await _open(tester, _Server());
      await _check(tester, text);
      expect(find.text(said), findsOneWidget);
      expect(_mayAgree(tester), isFalse);
      expect(asked, isEmpty);
    });
  }

  testWidgets('another text takes away the server that was shown', (tester) async {
    await _open(tester, _Server());
    await _check(tester, line);
    expect(_mayAgree(tester), isTrue);
    await tester.enterText(find.byKey(const ValueKey('business-move-line')), '$line ,');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-move-server')), findsNothing);
    expect(_mayAgree(tester), isFalse);
  });

  for (final (refusal, said) in [
    (_refused('other_business'), l10n.refusalMoveOtherBusiness),
    (_refused('place_taken'), l10n.refusalMovePlaceTaken),
    (const SocketException('gone'), l10n.businessMoveNotCertain),
  ]) {
    testWidgets('a yes that ends with $refusal says "$said" and the page reads again', (tester) async {
      final server = _Server()..refusal = refusal;
      await _open(tester, server);
      await _check(tester, line);
      final before = server.reads;
      await _tap(tester, 'business-move-agree');
      expect(find.text(said), findsOneWidget);
      expect(find.byType(BusinessMoveForm), findsOneWidget);
      expect(server.reads, greaterThan(before));
    });
  }

  testWidgets('a read that failed is not "nothing agreed", and is tried again', (tester) async {
    final server = _Server()..readFailure = const SocketException('off');
    await _open(tester, server);
    expect(find.text(l10n.readStateOffline), findsOneWidget);
    expect(find.text(l10n.businessMoveNothing), findsNothing);
    expect(find.byKey(const ValueKey('business-move-enter')), findsNothing);
    server.readFailure = null;
    await _tap(tester, 'business-move-retry');
    expect(find.text(l10n.businessMoveNothing), findsOneWidget);
  });

  testWidgets('a session without the second factor is asked for it; an older server says so', (tester) async {
    await _open(tester, _Server()..readFailure = _refused('second_factor'), aal2: false);
    expect(find.text(l10n.businessMoveLocked), findsOneWidget);
    await _tap(tester, 'business-move-show');
    expect(find.byType(SecondFactorSheet), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, _Server()..readFailure = const PostgrestException(message: 'no', code: PgCode.pgrstFunctionNotFound));
    expect(find.text(l10n.businessMoveUnknownHere), findsOneWidget);
  });

  testWidgets('the code for the new server is shown and copied, and nothing keeps it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final semantics = tester.ensureSemantics();
    await _open(tester, _Server()..current = _gone());
    expect(find.text(l10n.businessMoveReleased), findsOneWidget);
    expect(find.text(_release), findsOneWidget);
    expect(find.text(l10n.businessMoveReleaseUse), findsOneWidget);
    expect(find.byKey(const ValueKey('business-move-enter')), findsNothing);
    await _tap(tester, 'business-move-release-copy');
    expect(copied, _release);

    // the button a recorder would name does not carry the code
    expect(tester.getSemantics(find.byKey(const ValueKey('business-move-release-copy'))).label, isNot(contains(_release)));
    semantics.dispose();
    expect(TraceLogger.instance.entries.map((e) => '${e.message} ${e.error}').join(), isNot(contains(_release)));
    final kept = await SharedPreferences.getInstance();
    expect([for (final key in kept.getKeys()) '${kept.get(key)}'].join(), isNot(contains(_release)));
    expect('${_gone()}', isNot(contains(_release)));
  });

  testWidgets('360 px wide with double text in German, every state fits', (tester) async {
    const german = Locale('de');
    await _open(tester, _Server(), size: const Size(360, 740), textScale: 2, locale: german);
    await _check(tester, line);
    expect(find.byKey(const ValueKey('business-move-server')), findsOneWidget);
    await _tap(tester, 'business-move-agree');
    expect(find.byKey(const ValueKey('business-move-agreed')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, _Server()..current = _gone(), size: const Size(360, 740), textScale: 2, locale: german);
    await _tap(tester, 'business-move-release-copy');
    expect(tester.takeException(), isNull);
  });
}
