// SPDX-License-Identifier: AGPL-3.0-or-later
// #4522 — payment-term profiles. The rule of a due date (the days, then to the end of that month), the parts of a draft the server
// refuses, the rules the in-memory repository keeps like the server (a name kept once, one default never retired, a discount with
// its days or neither), the refusal each command names; and Master data › Payment-term profiles on a phone and on a desk: a
// profile added through its sheet, made the default, retired and brought back, the default never retired, a wrong value said.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/application/payment_term_profile_commands.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/presentation/payment_term_profile_names.dart';
import 'package:deskilo/features/money/presentation/screens/payment_term_profiles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart'
    show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

const _ws = 'ws-1';
const _workspace = Workspace(
  id: _ws,
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

Matcher _refused(String detail) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', DkCode.dkx03)
      .having((e) => e.details, 'details', detail),
);

Future<InMemoryPaymentTermProfiles> _pump(
  WidgetTester tester,
  Size size,
) async {
  final repo = InMemoryPaymentTermProfiles.starter(_ws);
  await pumpApp(
    tester,
    const PaymentTermProfilesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      paymentTermProfileRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<PaymentTermProfile> _profile(
  InMemoryPaymentTermProfiles repo,
  String code,
) async => (await repo.profiles(_ws)).firstWhere((p) => p.code == code);

void main() {
  group('the rule of a due date', () {
    test('a document is due its days after its date', () {
      expect(
        paymentTermDueOn(DateTime(2026, 1, 15), 30),
        DateTime(2026, 2, 14),
      );
      expect(
        paymentTermDueOn(DateTime(2026, 12, 20), 30),
        DateTime(2027, 1, 19),
      );
    });

    test('to the end of that month where the profile says so, as payment_term_due_on does', () {
      expect(
        paymentTermDueOn(DateTime(2026, 1, 15), 30, endOfMonth: true),
        DateTime(2026, 2, 28),
      );
      expect(
        paymentTermDueOn(DateTime(2026, 1, 15), 45, endOfMonth: true),
        DateTime(2026, 3, 31),
      );
      expect(
        paymentTermDueOn(DateTime(2028, 1, 31), 29, endOfMonth: true),
        DateTime(2028, 2, 29),
      );
    });
  });

  group('the due date a bill is proposed', () {
    const eom = PaymentTermProfile(
      id: 'p-eom',
      code: 'p_45eom',
      label: '45 end of month',
      dueDays: 45,
      endOfMonth: true,
    );
    test(
      'after its supplier\'s profile, else the supplier\'s days, else none',
      () {
        final day = DateTime(2026, 1, 15);
        expect(
          billDueOn(day, profileId: 'p-eom', days: 10, profiles: [eom]),
          DateTime(2026, 3, 31),
        );
        expect(
          billDueOn(day, profileId: 'p-gone', days: 10, profiles: [eom]),
          DateTime(2026, 1, 25),
        );
        expect(
          billDueOn(day, days: 10, profiles: [eom]),
          DateTime(2026, 1, 25),
        );
        expect(billDueOn(day), isNull);
      },
    );
  });

  test('a built-in profile is named by the app: net_<days> by its days, the business\'s own clauses as its terms (#4522, 1060)', () {
    final l10n = AppLocalizationsEn();
    PaymentTermProfile builtIn(String code, int days) =>
        PaymentTermProfile(id: code, code: code, dueDays: days, builtIn: true);
    expect(paymentTermProfileName(l10n, builtIn('net_30', 30)), l10n.paymentTermProfileNet(30));
    expect(paymentTermProfileName(l10n, builtIn('workspace_default', 30)), l10n.paymentTermProfileWorkspaceDefault);
    expect(
      paymentTermProfileName(l10n, const PaymentTermProfile(id: 'p', code: 'p_1', label: 'Monthly', dueDays: 45)),
      'Monthly',
    );
  });

  group('the parts of a draft the server refuses', () {
    test('a name, a term of 0..365 days, a discount with its days or neither, no negative penalty', () {
      expect(
        paymentTermDraftCheck(const PaymentTermProfileDraft(label: 'Net 30')),
        isEmpty,
      );
      expect(paymentTermDraftCheck(const PaymentTermProfileDraft()), {
        PaymentTermField.name,
      });
      expect(
        paymentTermDraftCheck(const PaymentTermProfileDraft(), builtIn: true),
        isEmpty,
      );
      expect(
        paymentTermDraftCheck(
          const PaymentTermProfileDraft(label: 'x', dueDays: 366),
        ),
        {PaymentTermField.dueDays},
      );
      expect(
        paymentTermDraftCheck(
          const PaymentTermProfileDraft(label: 'x', discountPercent: 2),
        ),
        {PaymentTermField.discount},
      );
      expect(
        paymentTermDraftCheck(
          const PaymentTermProfileDraft(
            label: 'x',
            discountPercent: 100,
            discountDays: 10,
          ),
        ),
        {PaymentTermField.discount},
      );
      expect(
        paymentTermDraftCheck(
          const PaymentTermProfileDraft(label: 'x', latePenaltyRate: -1),
        ),
        {PaymentTermField.penalty},
      );
    });
  });

  group('the in-memory profiles keep the server\'s rules', () {
    test('a name is kept once among the active ones', () async {
      final repo = InMemoryPaymentTermProfiles.starter(_ws);
      expect(
        repo.save(
          _ws,
          draft: const PaymentTermProfileDraft(label: ' net 30 '),
          requestId: 'r',
        ),
        _refused('label_taken'),
      );
    });

    test('one default, and the default is not retired', () async {
      final repo = InMemoryPaymentTermProfiles.starter(_ws);
      final eom = await _profile(repo, 'p_45eom');
      await repo.save(
        _ws,
        id: eom.id,
        draft: PaymentTermProfileDraft.of(eom).asDefault(),
        requestId: 'r-1',
      );
      expect(
        [
          for (final p in await repo.profiles(_ws))
            if (p.isDefault) p.code,
        ],
        ['p_45eom'],
      );
      expect(
        repo.setRetired(_ws, eom.id, retired: true, requestId: 'r-2'),
        _refused('default_retired'),
      );
    });

    test('a member is due after the profile asked for once the request is confirmed', () async {
      final repo = InMemoryPaymentTermProfiles.starter(_ws);
      final eom = await _profile(repo, 'p_45eom');
      final ask = await repo.requestMemberProfile(
        'm-2',
        profileId: eom.id,
        reason: 'agreed',
      );
      expect(await repo.memberProfileId(_ws, 'm-2'), isNull);
      repo.confirm(ask);
      expect(await repo.memberProfileId(_ws, 'm-2'), eom.id);
    });

    test('a command names the refusal by its reason', () async {
      final commands = PaymentTermProfileCommands(
        InMemoryPaymentTermProfiles.starter(_ws),
      );
      expect(
        await commands.save(
          _ws,
          draft: const PaymentTermProfileDraft(label: 'Net 30'),
        ),
        PaymentTermProfileProblem.nameTaken,
      );
      expect(
        await commands.save(
          _ws,
          draft: const PaymentTermProfileDraft(label: 'Odd', discountDays: 10),
        ),
        PaymentTermProfileProblem.discountInvalid,
      );
      expect(
        await commands.save(
          _ws,
          draft: const PaymentTermProfileDraft(label: 'Long', dueDays: 400),
        ),
        PaymentTermProfileProblem.daysInvalid,
      );
      expect(
        await commands.save(
          _ws,
          draft: const PaymentTermProfileDraft(label: 'Net 60', dueDays: 60),
        ),
        isNull,
      );
    });
  });

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('desk', const Size(1440, 900)),
  ]) {
    group('Master data › Payment-term profiles on a $name', () {
      testWidgets('the profiles read what they say, the default marked', (
        tester,
      ) async {
        await _pump(tester, size);
        expect(find.text('Net 30'), findsOneWidget);
        // #4795 -- the default said in the card's line on a phone, in its own column at the desk
        if (size.width < 600) {
          expect(find.text('Business default: Due 30 days after the date'), findsOneWidget);
        } else {
          expect(find.text('Business default'), findsOneWidget);
          expect(find.text('Due 30 days after the date'), findsOneWidget);
        }
        expect(
          find.textContaining(RegExp(r'^Due 45 days after the date, end of month: 2\s?% off when paid within 10 days$')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'one is added through its sheet, and a wrong value is said before anything is sent',
        (tester) async {
          final repo = await _pump(tester, size);
          await _tap(tester, const ValueKey('payment-term-profile-add'));
          await _type(tester, 'payment-term-profile-name', 'Net 60');
          await _type(tester, 'payment-term-profile-days', '400');
          await _tap(tester, const ValueKey('payment-term-profile-save'));
          expect(find.text('A term is 0 to 365 days.'), findsWidgets);
          expect(
            (await repo.profiles(_ws)).where((p) => p.label == 'Net 60'),
            isEmpty,
          );

          await _type(tester, 'payment-term-profile-days', '60');
          await _type(tester, 'payment-term-profile-discount', '2');
          await _tap(tester, const ValueKey('payment-term-profile-save'));
          expect(
            find.text('A discount needs its percent and its days, or neither.'),
            findsWidgets,
          );

          await _type(tester, 'payment-term-profile-discount-days', '10');
          await _tap(tester, const ValueKey('payment-term-profile-save'));
          final made = (await repo.profiles(_ws))
              .firstWhere((p) => p.label == 'Net 60');
          expect(
            (made.dueDays, made.discountPercent, made.discountDays),
            (60, 2.0, 10),
          );
          expect(find.text('Net 60'), findsOneWidget);
        },
      );

      testWidgets(
        'another is made the default, the default cannot be retired, one retired comes back',
        (tester) async {
          final repo = await _pump(tester, size);
          final net30 = await _profile(repo, 'p_net30');
          final eom = await _profile(repo, 'p_45eom');
          expect(await rowOffers(tester, 'payment-term-profile', 'retire', net30.id), isFalse);

          await tapRowAction(tester, 'payment-term-profile', 'default', eom.id);
          expect((await _profile(repo, 'p_45eom')).isDefault, isTrue);
          expect((await _profile(repo, 'p_net30')).isDefault, isFalse);

          await tapRowAction(tester, 'payment-term-profile', 'retire', net30.id);
          expect((await _profile(repo, 'p_net30')).retired, isTrue);
          expect(find.text('Retired'), findsWidgets);

          await tapRowAction(tester, 'payment-term-profile', 'restore', net30.id);
          expect((await _profile(repo, 'p_net30')).retired, isFalse);
        },
      );
    });
  }
}
