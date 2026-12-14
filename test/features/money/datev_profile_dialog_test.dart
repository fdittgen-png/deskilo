// SPDX-License-Identifier: AGPL-3.0-or-later
// #4532 — the DATEV dialog starts from the profile the issuer keeps: the numbers are filled in, so a second export needs none typed
// again; the export names the profile it took; and what is typed can be kept for the profile.
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_export_profile.dart';
import 'package:deskilo/features/money/presentation/widgets/export_accounts_dialogs.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _berlin = (
  id: 'p-berlin',
  label: 'Berlin',
  settings: DatevProfileSettings(consultantNumber: '1234567', clientNumber: '12345', costCentre: 'BER'),
);
const _hamburg = (
  id: 'p-hamburg',
  label: 'Hamburg',
  settings: DatevProfileSettings(consultantNumber: '7654321', clientNumber: '54321', accountLength: 5),
);

Future<DatevExportSettings?> _open(WidgetTester tester, {required List<DatevProfileChoice> profiles, bool mayKeep = true}) async {
  DatevExportSettings? result;
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open'),
        onPressed: () async => result = await showDatevAccountsDialog(
          context,
          costCentre: 'Atelier',
          initial: DatevAccounts(reference: ActiveTaxReference.current, chartCountry: 'DE'),
          profiles: profiles,
          mayKeep: mayKeep,
        ),
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return Future.value(result);
}

String _text(WidgetTester tester, String key) => tester.widget<AppTextField>(find.byKey(ValueKey(key))).controller.text;

void main() {
  testWidgets('the one profile of the business fills the numbers in, and the export names it', (tester) async {
    DatevExportSettings? answer;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () async => answer = await showDatevAccountsDialog(
            context,
            costCentre: 'Atelier',
            initial: DatevAccounts(reference: ActiveTaxReference.current, chartCountry: 'DE'),
            profiles: const [_berlin],
            mayKeep: true,
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'datev-consultant'), '1234567');
    expect(_text(tester, 'datev-client'), '12345');
    expect(_text(tester, 'datev-cost-centre'), 'BER');
    await tester.tap(find.byKey(const ValueKey('datev-accounts-confirm')));
    await tester.pumpAndSettle();
    expect(answer?.profileId, 'p-berlin');
    expect(answer?.consultantNumber, '1234567');
    expect(answer?.keep, isFalse);
  });

  testWidgets('another issuer is picked and its own numbers replace the first; typing without a profile keeps nothing unless asked', (tester) async {
    await _open(tester, profiles: const [_berlin, _hamburg]);
    expect(_text(tester, 'datev-consultant'), '', reason: 'two issuers: none is taken for the owner');
    await tester.tap(find.byKey(const ValueKey('datev-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hamburg').last);
    await tester.pumpAndSettle();
    expect(_text(tester, 'datev-consultant'), '7654321');
    expect(_text(tester, 'datev-account-length'), '5');
  });

  testWidgets('without the feature no profile and no keep switch are offered', (tester) async {
    await _open(tester, profiles: const [], mayKeep: false);
    expect(find.byKey(const ValueKey('datev-profile')), findsNothing);
    expect(find.byKey(const ValueKey('datev-keep-profile')), findsNothing);
    expect(find.byKey(const ValueKey('datev-consultant')), findsOneWidget);
  });
}
