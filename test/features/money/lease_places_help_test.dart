// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever chooses the places of a lease finds its help beside the title, and whoever looks for the rooms they rent finds the
// function by the words they would type.
import 'dart:async';

import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/lease_entries.dart' show LeaseStep;
import 'package:deskilo/features/money/presentation/widgets/premises_lease_flow.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/search_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

void main() {
  testWidgets('the help symbol of the places stands beside their title and opens their section', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [planPlacesOfTest(oneSite)],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SizedBox()),
        ),
      ),
    );
    final page = tester.element(find.byType(Scaffold));
    unawaited(showLeaseFlow(page, 'ws', currencyCode: 'EUR', at: LeaseStep.places));
    await tester.pumpAndSettle();
    final symbol = find.byWidgetPredicate((w) => w is HelpDot && w.anchor == MoneyHelpAnchor.moneyPurchasesLeasePlaces);
    expect(symbol, findsOneWidget);
    expect(find.byTooltip(tester.element(symbol).l10n.helpDotTooltipFor('Places it covers')), findsOneWidget);
  });

  test('the rooms we rent, which of them we use and what happens when the lease ends lead to the lease, in each language', () {
    for (final (language, words) in [
      ('en', ['rooms we rent', 'which rooms do we use', 'what happens when the lease ends']),
      ('de', ['gemietete räume', 'welche räume nutzen wir', 'was passiert am ende des mietvertrags']),
      ('fr', ['salles que nous louons', 'quelles salles utilisons-nous', 'que se passe-t-il à la fin du bail']),
      ('es', ['salas que alquilamos', 'qué salas usamos', 'qué pasa cuando termina el contrato']),
      ('it', ['sale che affittiamo', 'quali sale usiamo', 'cosa succede quando finisce il contratto']),
    ]) {
      final l10n = lookupAppLocalizations(Locale(language));
      final known = featureWords(l10n, WorkspaceFeature.premisesLease) ?? '';
      expect(words.where((w) => !known.contains(w)), isEmpty, reason: language);
    }
  });
}
