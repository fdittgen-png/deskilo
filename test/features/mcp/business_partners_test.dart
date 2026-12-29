// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The partners of a business that moved, on the page of its owner: whom the old server told, whom somebody has to tell, who agreed
// again; and on the new server the way to the invitation.
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/mcp/presentation/business_move_screen.dart';
import 'package:deskilo/features/mcp/providers/business_partners_providers.dart';
import 'package:deskilo/features/workspace/domain/business_partners.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();

/// A server that does not know the question.
class _OlderServer extends FakeBusinessMoveRepository {
  @override
  Future<BusinessPartners> partners(String workspaceId) => throw const PostgrestException(message: 'unknown', code: PgCode.pgrstFunctionNotFound);
}

/// The answer of a server, as it writes it: one partner in each of [states].
BusinessPartners _answer(List<String> states, {required bool left}) => BusinessPartners.fromJson({
  'left': left,
  'from_server': left ? null : 'old-server',
  'partners': [
    for (final (i, state) in states.indexed)
      {'link_id': 'l$i', 'side': i.isEven ? 'buyer' : 'seller', 'party_id': 'p$i', 'name': 'Partner $i', 'server': 'https://p$i.example',
        'state': state, 'told_at': state == 'told' ? '2026-12-03T09:00:00Z' : null},
  ],
});

/// Shows the page of the move over [server]; [old] is what the old server says, or how it fails.
Future<void> _open(WidgetTester tester, FakeBusinessMoveRepository server, {Future<BusinessPartners?> Function()? old, bool filmed = false,
    Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  await pumpApp(tester, const BusinessMoveScreen(), size: size, locale: locale, textScale: textScale, overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server),
    recordingPrivacyProvider.overrideWithValue(filmed),
    oldServerPartnersProvider.overrideWithValue((from, workspaceId) async {
      expect(from, 'old-server');
      return old?.call();
    }),
  ]);
  await tester.pumpAndSettle();
}

/// The words beside the partner number [i].
String _said(WidgetTester tester, int i) => tester.widget<Text>(find.byKey(ValueKey('move-partner-l$i'))).data!;

void main() {
  testWidgets('the old server says whom it told and whom it did not reach', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..told = _answer(['told', 'on_its_way', 'not_reached'], left: true));
    expect(_said(tester, 0), startsWith('Told on '));
    expect(_said(tester, 1), _l10n.movePartnerOnItsWay);
    expect(_said(tester, 2), _l10n.movePartnerNotReached);
    expect(find.byKey(const ValueKey('move-partner-invite-l0')), findsNothing, reason: 'the invitation is made on the new server');
  });

  testWidgets('the new server asks the old one, and leads to the invitation until the partner agreed', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..told = _answer(['waits', 'waits', 'agreed'], left: false),
        old: () async => _answer(['told', 'not_reached', 'told'], left: true));
    expect(_said(tester, 0), startsWith('Told on '));
    expect(_said(tester, 1), _l10n.movePartnerNotReached);
    expect(_said(tester, 2), _l10n.movePartnerAgreed);
    expect(find.byKey(const ValueKey('move-partner-invite-l1')), findsOneWidget);
    expect(find.byKey(const ValueKey('move-partner-invite-l2')), findsNothing);
  });

  testWidgets('without the old server it says who knows, and does not guess', (tester) async {
    for (final old in <Future<BusinessPartners?> Function()>[() async => null, () async => throw StateError('signed out')]) {
      await _open(tester, FakeBusinessMoveRepository()..told = _answer(['waits', 'a_newer_word'], left: false), old: old);
      expect(_said(tester, 0), _l10n.movePartnerUnknown);
      expect(_said(tester, 1), _l10n.movePartnerUnknown);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('no partners, and a server that does not tell: nothing', (tester) async {
    for (final server in [FakeBusinessMoveRepository()..told = _answer(const [], left: true), _OlderServer()]) {
      await _open(tester, server);
      expect(find.byKey(const ValueKey('move-partners')), findsNothing);
      expect(find.byKey(const ValueKey('move-partners-retry')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('filmed, no partner can be read', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..told = _answer(['told'], left: true), filmed: true);
    expect(find.byKey(const ValueKey('move-partner-l0')), findsOneWidget);
    expect(find.textContaining('Partner 0'), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('German with large text fits ${size.width}', (tester) async {
      await _open(tester, FakeBusinessMoveRepository(), size: size, locale: const Locale('de'), textScale: 2);
      await tester.ensureVisible(find.byKey(const ValueKey('move-partner-invite-demo-silent')));
      expect(tester.takeException(), isNull);
    });
  }
}
