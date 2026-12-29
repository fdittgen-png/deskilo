// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The additions beside the levels: an answer, a level and a quick start bring what their name says, and nothing else.
//   * No answer of a shop switches on classes; invoices switch on no quote, order, project or till.
//   * A quick start names its additions itself and leaves a salon without places.
//   * For each kind of business the usual answers switch on the list written here and nothing off; a second pass changes
//     nothing. A no gives back what its yes brought.
//   * The pure evaluator, for every level vector the answers can give x every single addition, every pair, all but one
//     and all: a plan from nothing never leaves a feature whose parent stays off;
//     a missing parent is a conflict.
//   * Fixtures: a custom addition stays as it is, and one that is on stays on when a level is applied again; a dormant
//     child stays stored; an addition whose parent stays off is a conflict, never applied, and so is what rests on it.
import 'package:deskilo/core/demo/seed/demo_flags.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/setup_answer_combinations.dart';
import '../../helpers/setup_answer_plans.dart';

/// The picks of additions the evaluator is asked for: none, each alone, every pair, all but one and all. An addition
/// meets another only through a parent feature, so the pairs hold every way two of them can meet.
Set<Set<String>> _picks() {
  final ids = [for (final a in setupAdditions) a.id];
  return {
    <String>{},
    ids.toSet(),
    for (final (i, a) in ids.indexed) ...[
      {a},
      {...ids}..remove(a),
      for (final b in ids.skip(i + 1)) {a, b},
    ],
  };
}

SetupLevelVector _lowest() => {
  for (final p in SetupProcess.values) p: setupLevels[p]!.first.id,
};

void main() {
  test('for each kind the usual answers switch on exactly this list', () {
    for (final kind in KnownBusinessKind.values) {
      final plan = usualPlanOf(newBusinessOf(kind), kind);
      expect(plan.change.switchOff, isEmpty, reason: kind.name);
      expect(plan.change.conflicts, isEmpty, reason: kind.name);
      expect(plan.gaps, isEmpty, reason: kind.name);
      expect({for (final f in plan.change.switchOn) f.name}, usualSetupFeatures[kind], reason: kind.name);
    }
  });

  test('a second pass changes nothing', () {
    for (final kind in KnownBusinessKind.values) {
      final stored = newBusinessOf(kind);
      final after = featuresAfter(stored, usualPlanOf(stored, kind).change);
      expect(usualPlanOf(after, kind).change.isEmpty, isTrue, reason: '${kind.name}: the usual answers again');
      expect(planOfKind(after, kind).change.isEmpty, isTrue, reason: '${kind.name}: opened, nothing said');
    }
  });

  test('a shop with a no to stock gives the stock back', () {
    const shop = KnownBusinessKind.shop;
    final stored = newBusinessOf(shop);
    final stock = setupAdditionOf('stock')!.features;
    expect(stored, contains(WorkspaceFeature.stockManagement));
    final no = planOfKind(stored, shop, no: {'keeps_stock'}).change;
    expect(no.switchOn, isEmpty, reason: 'a no brings nothing');
    expect(no.switchOff.toSet(), stored.intersection(stock));
    expect(featuresAfter(stored, no), contains(WorkspaceFeature.counterReceipts), reason: 'nobody asked about the till');
  });

  test('no answer of a shop switches on classes', () {
    final asked = {
      for (final q in setupQuestionTable)
        if (q.askedOf.contains(KnownBusinessKind.shop)) q.id,
    };
    for (final (name, answers) in [
      for (final q in asked) (q, SetupAnswers({q})),
      ('every answer', SetupAnswers(asked)),
    ]) {
      final change = planOfKind(const {}, KnownBusinessKind.shop, answers: answers).change;
      expect(change.switchOn.where((f) => f.name.startsWith('session')), isEmpty, reason: name);
    }
  });

  test('what the levels bundled stands in one addition each, and in no level', () {
    const expected = {
      'sessions': {
        WorkspaceFeature.sessions,
        WorkspaceFeature.sessionPasses,
        WorkspaceFeature.sessionNotices,
        WorkspaceFeature.sessionAppointments,
        WorkspaceFeature.sessionRequests,
      },
      'teachers': {
        WorkspaceFeature.sessionRoomReservations,
        WorkspaceFeature.sessionRoomHire,
        WorkspaceFeature.sessionFreelanceFees,
      },
      'member_invoices': {
        WorkspaceFeature.usageReport,
        WorkspaceFeature.useCatalogue,
        WorkspaceFeature.subscriptionInvoices,
        WorkspaceFeature.usageInvoices,
        WorkspaceFeature.usageRecords,
        WorkspaceFeature.memberPaymentTerms,
        WorkspaceFeature.settlementFold,
        WorkspaceFeature.expenseRepartition,
        WorkspaceFeature.expenseRepartitionWizard,
      },
      'quotes': {
        WorkspaceFeature.customerQuotes,
      },
      'orders': {
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.oneTimeCustomers,
        WorkspaceFeature.deliveryCharges,
        WorkspaceFeature.customerItemCodes,
        WorkspaceFeature.interWorkspaceOrders,
        WorkspaceFeature.businessesOnOtherServers,
      },
      'projects': {
        WorkspaceFeature.serviceFulfilment,
        WorkspaceFeature.projectSchedule,
        WorkspaceFeature.projectTime,
        WorkspaceFeature.projectMilestones,
      },
      'till': {
        WorkspaceFeature.counterReceipts,
        WorkspaceFeature.counterTillSessions,
        WorkspaceFeature.counterOfflineCash,
        WorkspaceFeature.counterTillLayout,
        WorkspaceFeature.counterReceiptPrinter,
        WorkspaceFeature.counterEmbeddedTerminal,
        WorkspaceFeature.counterCashReasons,
        WorkspaceFeature.counterStockOnKeys,
        WorkspaceFeature.tillCategories,
        WorkspaceFeature.counterTagSales,
        WorkspaceFeature.counterTseDe,
        WorkspaceFeature.counterIscaFr,
      },
      'premises': {
        WorkspaceFeature.premisesLease,
        WorkspaceFeature.assetRegister,
      },
      'sites': {
        WorkspaceFeature.multiSite,
      },
      'client_records': {
        WorkspaceFeature.clientRecords,
      },
      'staff': {
        WorkspaceFeature.employees,
        WorkspaceFeature.memberAbsences,
      },
    };
    final levelled = {
      for (final levels in setupLevels.values)
        for (final level in levels) ...level.features,
    };
    for (final MapEntry(key: id, value: features) in expected.entries) {
      expect(setupAdditionOf(id)?.features, features, reason: id);
      expect(levelled.intersection(features), isEmpty, reason: id);
    }
    expect(setupAdditions, hasLength(17));
    expect(
      [for (final a in setupAdditions) ...a.features].length,
      {for (final a in setupAdditions) ...a.features}.length,
      reason: 'no feature stands in two additions',
    );
  });

  test('invoices switch on no quote, order, project or till, and nothing of the members', () {
    final change = planSetupLevels(
      stored: const {},
      current: _lowest(),
      chosen: {..._lowest(), SetupProcess.money: 'invoices'},
    );
    expect(change.switchOn, contains(WorkspaceFeature.standaloneInvoicing));
    for (final id in ['sessions', 'teachers', 'member_invoices', 'quotes', 'orders', 'projects', 'till']) {
      expect(change.switchOn.toSet().intersection(setupAdditionOf(id)!.features), isEmpty, reason: id);
    }
  });

  test('purchases switch on no till, no lease and no cost shared among members', () {
    final change = planSetupLevels(
      stored: const {},
      current: _lowest(),
      chosen: {..._lowest(), SetupProcess.money: 'invoices', SetupProcess.purchases: 'full'},
    );
    expect(change.switchOn, contains(WorkspaceFeature.purchaseOrders));
    for (final id in ['till', 'premises', 'member_invoices', 'stock']) {
      expect(change.switchOn.toSet().intersection(setupAdditionOf(id)!.features), isEmpty, reason: id);
    }
  });

  test('a business with a board gets no client records and no staff list', () {
    const answers = SetupAnswers({'organised'});
    final vector = {
      for (final MapEntry(key: p, value: r) in recommendSetupLevels(answers).entries) p: r.level,
    };
    expect(vector[SetupProcess.community], 'organised');
    final change = planSetupLevels(stored: const {}, current: _lowest(), chosen: vector);
    expect(change.switchOn, contains(WorkspaceFeature.validationChain));
    for (final f in [WorkspaceFeature.clientRecords, WorkspaceFeature.employees, WorkspaceFeature.memberAbsences]) {
      expect(change.switchOn, isNot(contains(f)), reason: f.name);
    }
    // each of the two is one switch beside the lowest level and rests on nothing else, not even on every feature of that
    // level: here none is on
    final asked = planSetupLevels(
      stored: const {},
      current: _lowest(),
      chosen: _lowest(),
      additions: const {'client_records': true, 'staff': true},
    );
    expect(asked.conflicts, isEmpty);
    expect(asked.switchOn.toSet(), {
      WorkspaceFeature.clientRecords,
      WorkspaceFeature.employees,
      WorkspaceFeature.memberAbsences,
    });
  });

  group('a quick start', () {
    /// What [preset] plans for a new business that books places or none, as the levels page asks it.
    SetupLevelChange start(SetupPreset preset, {required bool booksPlaces}) {
      final quick = setupQuickStart(preset, booksPlaces: booksPlaces);
      expect(setupVectorGaps(quick.levels), isEmpty, reason: preset.name);
      return planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: quick.levels,
        additions: {for (final id in quick.additions) id: true},
      );
    }

    test('leaves a salon without places', () {
      for (final preset in SetupPreset.values) {
        final change = start(preset, booksPlaces: false);
        expect(change.processes, isNot(contains(SetupProcess.bookings)), reason: preset.name);
        expect(change.conflicts, isEmpty, reason: preset.name);
        for (final f in [
          WorkspaceFeature.placeBooking,
          WorkspaceFeature.kioskMode,
          WorkspaceFeature.carnets,
          WorkspaceFeature.guestPasses,
        ]) {
          expect(change.switchOn, isNot(contains(f)), reason: '${preset.name}: ${f.name}');
        }
      }
    });

    test('the quick start Complete names them: client records and staff, the others neither', () {
      const both = {'client_records', 'staff'};
      for (final booksPlaces in [true, false]) {
        for (final preset in SetupPreset.values) {
          final named = setupQuickStart(preset, booksPlaces: booksPlaces).additions.intersection(both);
          expect(named, preset == SetupPreset.complet ? both : isEmpty, reason: '${preset.name}, places $booksPlaces');
        }
      }
      expect(
        start(SetupPreset.complet, booksPlaces: false).switchOn,
        containsAll([WorkspaceFeature.clientRecords, WorkspaceFeature.employees, WorkspaceFeature.memberAbsences]),
      );
    });

    test('names its additions, and applies every one of them where places are booked', () {
      const standard = {'payment_reminders', 'carnets', 'guest_passes', 'report_design', 'member_invoices'};
      const expected = {
        SetupPreset.essentiel: <String>{},
        SetupPreset.standard: standard,
        SetupPreset.complet: {...standard, 'door_tablet', 'stock', 'sites', 'client_records', 'staff'},
      };
      for (final MapEntry(key: preset, value: additions) in expected.entries) {
        final change = start(preset, booksPlaces: true);
        expect(change.switchOn, contains(WorkspaceFeature.placeBooking), reason: preset.name);
        expect(change.conflicts, isEmpty, reason: preset.name);
        expect(change.additions.keys.toSet(), additions, reason: preset.name);
      }
    });
  });

  test(
    'every answer x every selection of additions leaves no orphan',
    () {
      // the plan reads the vector only: answers that give the same one are asked once
      final vectors = <String, SetupLevelVector>{};
      for (final answers in everySetupAnswers()) {
        final vector = {for (final MapEntry(key: p, value: r) in recommendSetupLevels(answers).entries) p: r.level};
        vectors['$vector'] = vector;
      }
      final picks = _picks();
      for (final vector in vectors.values) {
        for (final pick in picks) {
          final on = planSetupLevels(
            stored: const {},
            current: _lowest(),
            chosen: vector,
            additions: {for (final a in setupAdditions) a.id: pick.contains(a.id)},
          ).switchOn.toSet();
          for (final f in on) {
            final parent = featureManifest[f]?.requires;
            if (parent != null && !on.contains(parent)) {
              fail('$f is on without $parent ($vector, additions $pick)');
            }
          }
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  group('fixtures', () {
    final invoices = {..._lowest(), SetupProcess.money: 'invoices'};
    final storedInvoices = setupFeatureDelta(invoices).on;

    test('a custom addition (dunning on, its reminders off) stays as it is when another level changes', () {
      final stored = {...storedInvoices, WorkspaceFeature.dunning}
        ..remove(WorkspaceFeature.paymentReminders);
      expect(
        currentSetupAdditions(stored)['payment_reminders'],
        SetupAdditionState.partial,
      );
      final change = planSetupLevels(
        stored: stored,
        current: invoices,
        chosen: {...invoices, SetupProcess.presentation: 'public'},
      );
      expect(
        change.flags.keys,
        isNot(contains(WorkspaceFeature.dunning.dbKey)),
      );
      expect(
        change.flags.keys,
        isNot(contains(WorkspaceFeature.paymentReminders.dbKey)),
      );
    });

    test('a dormant child (a badge on, the kiosk off) stays stored when nothing touches the tablet', () {
      final simple = {..._lowest(), SetupProcess.bookings: 'simple'};
      final stored = {
        ...setupFeatureDelta(simple).on,
        WorkspaceFeature.qrBadges,
      };
      final change = planSetupLevels(
        stored: stored,
        current: simple,
        chosen: simple,
      );
      expect(change.isEmpty, isTrue);
    });

    test('invoices alone request none of the four money additions', () {
      final change = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: invoices,
      );
      for (final f in [
        WorkspaceFeature.paymentReminders,
        WorkspaceFeature.carnets,
        WorkspaceFeature.guestPasses,
      ]) {
        expect(change.switchOn, isNot(contains(f)), reason: f.name);
      }
    });

    test('an addition that is on stays on when a level is applied again', () {
      final held = {
        for (final id in ['sessions', 'orders', 'till']) ...setupAdditionOf(id)!.features,
      };
      final stored = {...storedInvoices, ...held};
      // the same level, a higher and a lower one of the process that bundled them before
      for (final chosen in [
        invoices,
        {...invoices, SetupProcess.purchases: 'full'},
        {...invoices, SetupProcess.money: 'statements'},
      ]) {
        final change = planSetupLevels(stored: stored, current: invoices, chosen: chosen);
        if (chosen == invoices) expect(change.isEmpty, isTrue, reason: 'applied untouched, nothing changes');
        expect(change.switchOff.toSet().intersection(held), isEmpty, reason: '$chosen');
      }
    });

    test('client records and staff that are on stay on, whatever the community level', () {
      final held = {...setupAdditionOf('client_records')!.features, ...setupAdditionOf('staff')!.features};
      final organised = {..._lowest(), SetupProcess.community: 'organised'};
      final stored = {
        for (final level in setupLevels[SetupProcess.community]!) ...level.features,
        ...held,
      };
      for (final chosen in [organised, _lowest()]) {
        final change = planSetupLevels(stored: stored, current: organised, chosen: chosen);
        expect(change.switchOff.toSet().intersection(held), isEmpty, reason: '$chosen');
      }
    });

    test('the rooms of the teachers need the classes first, and fall with them', () {
      final alone = planSetupLevels(
        stored: storedInvoices,
        current: invoices,
        chosen: invoices,
        additions: const {'teachers': true},
      );
      expect(alone.conflicts, {
        'teachers': [WorkspaceFeature.sessions],
      });
      expect(alone.isEmpty, isTrue);
      final both = planSetupLevels(
        stored: storedInvoices,
        current: invoices,
        chosen: invoices,
        additions: const {'teachers': true, 'sessions': true},
      );
      expect(both.conflicts, isEmpty);
      expect(both.switchOn, contains(WorkspaceFeature.sessionRoomHire));
      // no money: the classes are refused, and the door tablet that would have stood on them with them
      final neither = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: _lowest(),
        additions: const {'door_tablet': true, 'sessions': true},
      );
      expect(neither.conflicts.keys.toSet(), {'door_tablet', 'sessions'});
      expect(neither.switchOn, isEmpty);
    });

    test('an addition whose parent stays off is a conflict, never applied', () {
      final change = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: _lowest(),
        additions: const {'door_tablet': true},
      );
      expect(
        change.conflicts['door_tablet'],
        contains(WorkspaceFeature.placeBooking),
      );
      expect(change.switchOn, isNot(contains(WorkspaceFeature.kioskMode)));
      expect(change.additions, isEmpty);
    });

    test('a tablet at the door asks for the door tablet only, no level, rooms, parking or sites', () {
      for (final before in ['books_places', 'gives_sessions']) {
        final stored = {
          ...planOfKind(const {}, KnownBusinessKind.studio, answers: SetupAnswers({before})).change.switchOn,
        };
        final change = planOfKind(stored, KnownBusinessKind.studio, yes: {'door_tablet'}).change;
        expect(change.additions, {'door_tablet': true}, reason: before);
        expect(change.processes, isEmpty, reason: before);
        expect(change.switchOn.toSet(), setupAdditionOf('door_tablet')!.features, reason: before);
      }
      // a business with half of the first bookings level on is told what the tablet needs, and gets none of it unasked
      final half = planOfKind({WorkspaceFeature.placeBooking}, KnownBusinessKind.studio, yes: {'door_tablet'}).change;
      expect(half.isEmpty, isTrue);
      expect(half.conflicts['door_tablet'], isNotEmpty);
    });
  });

  test('a file names its additions; an unknown one is kept as unsupported, a strange value is no statement', () {
    const xml =
        '<deskilo-workspace><setup><profile catalogue="2">'
        '<addition id="door_tablet" value="on"/><addition id="carnets" value="partial"/>'
        '<addition id="laundry_robot" value="on"/><addition id="stock" value="maybe"/>'
        '</profile></setup></deskilo-workspace>';
    final profile = SetupProfile.fromWorkspaceXml(xml)!;
    expect(profile.provenance.catalogueVersion, 2);
    expect(profile.additions, {'door_tablet': 'on', 'carnets': 'partial', 'laundry_robot': 'on'});
    expect(profile.unsupportedAdditions, {'laundry_robot'});
  });

  test('the Demo head shows the additions on, and the stock as custom (a stock child is left off)', () {
    final states = currentSetupAdditions(resolveEnabledFeatures(demoFeatureFlags));
    expect(states['door_tablet'], SetupAdditionState.on);
    expect(states['payment_reminders'], SetupAdditionState.on);
    expect(states['stock'], SetupAdditionState.partial);
  });
}
