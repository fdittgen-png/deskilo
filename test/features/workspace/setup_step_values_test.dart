// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup guide says stands behind a step: the country and its money, the days and hours, the prices, the VAT
// and the approvals, in the words of the person, and what it says while a value cannot be read.
import 'dart:async';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/presentation/setup_step_values.dart';
import 'package:deskilo/features/workspace/presentation/setup_step_words.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// A step called [id] whose value is [value].
SetupStepStatus _step(String id, SetupStepValue value) => SetupStatus.fromJson({
  'steps': [
    {
      'step': id,
      'milestone': 'invoice',
      'required': true,
      'route': '/setup/step/$id',
      'state': 'ready',
      'value': value.name,
    },
  ],
  'milestones': const <Object>[],
}).steps.single;

/// The bands of [fees], one after the other.
List<FeeBand> _bands(List<int> fees) => [
  for (final (i, fee) in fees.indexed)
    FeeBand(id: 'b$i', workspaceId: 'w', fromPct: i * 10, toPct: i * 10 + 10, feeCents: fee, overageFeeCents: 0),
];

/// A rule of its own for each of [types].
List<ValidationPolicy> _rules(List<String?> types) => [for (final t in types) ValidationPolicy.defaults('w', t)];

/// The line the guide writes under [step] for a person who reads [language].
Future<String> _line(
  WidgetTester tester,
  SetupStepStatus step, {
  String language = 'en',
  List<Override> overrides = const [],
  Workspace Function(Workspace)? business,
}) async {
  final l10n = await AppLocalizations.delegate.load(Locale(language));
  late String line;
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(pinFormats: false),
        if (business != null)
          currentWorkspaceProvider.overrideWith(
            (ref) async => business((await ref.watch(myWorkspacesProvider.future)).first),
          ),
        // amounts and days as a person of this language reads them
        ...formatPinOverrides(locale: language),
        ...overrides,
      ],
      child: MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) {
            line = setupStepLine(l10n, step, hasPlaces: true, value: setupStepValueOf(context, ref, step));
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return line;
}

/// A value that is not known: still being read, or refused.
final _unknown = <String, Future<List<FeeBand>> Function()>{
  'is still read': () => Completer<List<FeeBand>>().future,
  'cannot be read': () => Future.error(StateError('refused')),
};

void main() {
  const locales = ['en', 'de', 'fr', 'es', 'it'];

  testWidgets('the first step says country, currency and time zone in five languages', (tester) async {
    const lines = {
      'en': 'Usual values: Italy, EUR, Rome time',
      'de': 'Übliche Werte: Italien, EUR, Zeitzone Rom',
      'fr': 'Valeurs habituelles : Italie, EUR, fuseau horaire Rome',
      'es': 'Valores habituales: Italia, EUR, zona horaria Roma',
      'it': 'Valori abituali: Italia, EUR, fuso orario Roma',
    };
    for (final language in locales) {
      final line = await _line(
        tester,
        _step('basics', SetupStepValue.usual),
        language: language,
        business: (w) => w.copyWith(countryCode: 'IT', currencyCode: 'EUR', timezone: 'Europe/Rome'),
      );
      expect(line, lines[language]);
    }
  });

  testWidgets('a step a person settled says its value alone, with a capital', (tester) async {
    expect(
      await _line(
        tester,
        _step('approvals', SetupStepValue.set),
        overrides: [validationPoliciesProvider.overrideWith((ref) async => const [])],
      ),
      'No approvals',
    );
    // a step that has no value line says that it is done
    expect(await _line(tester, _step('invite', SetupStepValue.set)), 'Done');
    expect(await _line(tester, _step('numbering', SetupStepValue.usual)), 'Usual values');
  });

  test('open days read as a row, one by one, or every day', () async {
    const format = AppFormat.fallback;
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    String? days(List<int> open) => setupOpenDaysText(en, format, open);
    expect(days([5, 4, 3, 2, 1]), 'Monday to Friday');
    expect(days([1, 3, 4, 5, 7]), 'Monday, Wednesday to Friday, Sunday');
    expect(days([6, 7]), 'Saturday, Sunday');
    expect(days([1, 2, 3, 4, 5, 6, 7]), 'every day');
    expect(days([]), isNull);
  });

  testWidgets('the hours say the days and, with places, the times', (tester) async {
    final line = await _line(
      tester,
      _step('hours', SetupStepValue.usual),
      overrides: [
        openWeekdaysProvider.overrideWith((ref) async => [1, 2, 3, 4, 5]),
      ],
    );
    expect(line, matches(r'^Usual values: Monday to Friday, 0?8:00.*–(17|5):00.*$'));
  });

  testWidgets('one fee is an amount a month, several say how many and their range', (tester) async {
    const three = {
      'en': '3 fees, from €0.00 to €250.00 a month',
      'de': '3 Gebühren, von 0,00 € bis 250,00 € im Monat',
      'fr': '3 tarifs, de 0,00 € à 250,00 € par mois',
      'es': '3 cuotas, de 0,00 € a 250,00 € al mes',
      'it': '3 canoni, da 0,00 € a 250,00 € al mese',
    };
    const one = {
      'en': '€50.00 a month',
      'de': '50,00 € im Monat',
      'fr': '50,00 € par mois',
      'es': '50,00 € al mes',
      'it': '50,00 € al mese',
    };
    // the amount carries spaces that do not break
    String plain(String s) => s.replaceAll(RegExp(r'\s'), ' ');
    for (final language in locales) {
      Future<String> priced(List<int> fees) async => plain(
        await _line(
          tester,
          _step('pricing', SetupStepValue.set),
          language: language,
          overrides: [feeBandsProvider.overrideWith((ref) async => _bands(fees))],
          business: (w) => w.copyWith(currencyCode: 'EUR'),
        ),
      );
      expect(await priced([0, 12000, 25000]), three[language]);
      expect(await priced([5000]), one[language]);
      expect(await priced([5000, 5000]), one[language], reason: 'everybody pays the same');
    }
  });

  testWidgets('VAT names the rates in force, or that the business charges none', (tester) async {
    VatRate rate(double percent, {bool active = true}) =>
        VatRate.fromRow({'id': '$percent', 'label': 'r', 'percent': percent, 'active': active});
    Future<String> vat(String regime) => _line(
      tester,
      _step('vat', SetupStepValue.usual),
      overrides: [
        vatRatesProvider.overrideWith((ref) async => [rate(5.5), rate(20), rate(10, active: false)]),
      ],
      business: (w) => w.copyWith(vatRegime: regime),
    );
    expect(await vat('vat_registered'), matches(r'^Usual values: 20\s?%, 5\.5\s?%$'));
    expect(await vat('exempt'), 'Usual values: you charge no VAT');
    expect(await vat('not_subject'), 'Usual values: you charge no VAT');
  });

  testWidgets('approvals count the kinds of request that ask for one', (tester) async {
    const lines = {
      'en': ('1 kind of request needs an approval', '2 kinds of request need an approval'),
      'de': ('1 Art von Anfrage braucht eine Freigabe', '2 Arten von Anfragen brauchen eine Freigabe'),
      'fr': ('1 type de demande nécessite une validation', '2 types de demandes nécessitent une validation'),
      'es': ('1 tipo de solicitud necesita una aprobación', '2 tipos de solicitud necesitan una aprobación'),
      'it': ("1 tipo di richiesta richiede un'approvazione", "2 tipi di richiesta richiedono un'approvazione"),
    };
    Future<String> asking(String language, List<String?> types) => _line(
      tester,
      _step('approvals', SetupStepValue.set),
      language: language,
      overrides: [validationPoliciesProvider.overrideWith((ref) async => _rules(types))],
    );
    for (final language in locales) {
      expect((
        await asking(language, [null, 'expense']),
        await asking(language, ['expense', 'refund']),
      ), lines[language]);
    }
    // the default rule alone counts no kinds, and it is not "no approvals" either
    expect(await asking('en', [null]), 'Done');
  });

  for (final MapEntry(key: name, value: read) in _unknown.entries) {
    testWidgets('a value that $name leaves the line as it was', (tester) async {
      final overrides = [feeBandsProvider.overrideWith((ref) => read())];
      expect(await _line(tester, _step('pricing', SetupStepValue.usual), overrides: overrides), 'Usual values');
      expect(await _line(tester, _step('pricing', SetupStepValue.set), overrides: overrides), 'Done');
    });
  }

  testWidgets('a step that is missing says what it is about and reads nothing', (tester) async {
    var asked = false;
    final line = await _line(
      tester,
      _step('pricing', SetupStepValue.missing),
      overrides: [
        feeBandsProvider.overrideWith((ref) async {
          asked = true;
          return const <FeeBand>[];
        }),
      ],
    );
    expect(line, isNot(anyOf('Done', startsWith('Usual'))));
    expect(asked, isFalse);
  });
}
