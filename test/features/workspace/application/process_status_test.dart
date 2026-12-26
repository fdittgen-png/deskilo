// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1327 — process state is derived, never stored: Active, Partial,
// Available and Needs attention follow the audit's definitions over the
// live registry, a partial process answers both the Active and the
// Available filter, and a card's dependency warning names only the
// prerequisites another process owns that are not already on.
import 'package:deskilo/features/workspace/application/process_activation.dart';
import 'package:deskilo/features/workspace/application/process_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:flutter_test/flutter_test.dart';

ProcessStatus _status(Map<String, dynamic> flags, String key) =>
    processStatuses(
      // #2566 — the platform features that ship on are stated, not inherited.
      resolveEnabledFeatures({...platformFeaturesOnByDefault, ...flags}),
    ).singleWhere((s) => s.process.key == key);

void main() {
  test('a process whose every feature is on is Active', () {
    // #1607, #2504 — mcpAccess and webMcp ship OFF, so integrations is Active once the
    // one flag it does not start with is on; the other three are defaults.
    final status = _status(const {'mcpAccess': true, 'webMcp': true}, 'integrations');
    expect(status.state, ProcessState.active);
    expect(status.activeSubprocessCount, status.subprocesses.length);
    expect(status.outsidePrerequisites, isEmpty);
  });

  test(
    'some features on is Partial, and matches both Active and Available',
    () {
      final status = _status(const {}, 'membershipCommerce');
      expect(status.state, ProcessState.partial);
      expect(status.matches(ProcessFilter.active), isTrue);
      expect(status.matches(ProcessFilter.available), isTrue);
      expect(status.matches(ProcessFilter.needsAttention), isFalse);
    },
  );

  test('none on is Available, and warns about a prerequisite from another '
      'process', () {
    final status = _status(const {
      'moneyTab': false,
      'services': false,
      'priceNegotiations': false,
      'memberPaymentTerms': false,
      'paymentTermProfiles': false,
      'serviceCategories': false,
      'accountingExportProfiles': false,
    }, 'membershipCommerce');

    expect(status.state, ProcessState.available);
    expect(status.matches(ProcessFilter.active), isFalse);
    expect(
      status.outsidePrerequisites,
      [
        (feature: WorkspaceFeature.moneyTab, processKey: 'billingPayments'),
        // a counter receipt is a standalone invoice (CS1, #4184): billing's, and off until switched on
        (feature: WorkspaceFeature.standaloneInvoicing, processKey: 'billingPayments'),
        // and a pass that is given back is credited
        (feature: WorkspaceFeature.invoiceCreditNotes, processKey: 'billingPayments'),
      ],
      reason:
          'invoicing is still stored on, so it is not named: switching '
          'the process on would not change it',
    );
  });

  test('a feature stored on behind a switched-off parent Needs attention, '
      'and names the switch it waits for', () {
    final status = _status(const {'kioskMode': false}, 'workspaceAccess');

    expect(status.state, ProcessState.needsAttention);
    expect(status.matches(ProcessFilter.needsAttention), isTrue);
    final physical = status.subprocesses.singleWhere(
      (s) => s.subprocess.key == 'physicalAccess',
    );
    expect(physical.state, ProcessState.needsAttention);
    expect(
      physical.heldBack,
      contains((
        feature: WorkspaceFeature.nfcBadges,
        waitingFor: WorkspaceFeature.kioskMode,
      )),
    );
    expect(physical.off, contains(WorkspaceFeature.kioskMode));
  });

  test('a chain two deep waits for its NEAREST switched-off link', () {
    // badgeSignIn -> nfcBadges -> kioskMode.
    final status = _status(const {
      'badgeSignIn': true,
      'nfcBadges': false,
    }, 'workspaceAccess');
    final physical = status.subprocesses.singleWhere(
      (s) => s.subprocess.key == 'physicalAccess',
    );
    expect(
      physical.heldBack,
      contains((
        feature: WorkspaceFeature.badgeSignIn,
        waitingFor: WorkspaceFeature.nfcBadges,
      )),
    );
  });

  test('counts add up: every selectable feature is on, off or held back', () {
    for (final status in processStatuses(resolveEnabledFeatures(const {}))) {
      for (final sub in status.subprocesses) {
        expect(
          sub.capabilityCount,
          sub.subprocess.capabilities.length,
          reason: sub.subprocess.key,
        );
      }
    }
  });

  group('#4875 -- another country\'s feature', () {
    final raw = resolveEnabledFeatures({
      ...platformFeaturesOnByDefault,
      for (final f in WorkspaceFeature.values) f.dbKey: true,
    })..removeAll({WorkspaceFeature.counterTseDe, WorkspaceFeature.mtdSubmission});
    final hidden = notSelectableIn('FR', raw);

    test('does not lower a French process\'s state, nor its subprocess count', () {
      final statuses = processStatuses(raw, internal: hidden);
      for (final key in ['membershipCommerce', 'billingPayments']) {
        final status = statuses.singleWhere((s) => s.process.key == key);
        final offNames = [for (final s in status.subprocesses) ...s.off];
        expect(offNames, isNot(contains(WorkspaceFeature.counterTseDe)), reason: key);
        expect(offNames, isNot(contains(WorkspaceFeature.mtdSubmission)), reason: key);
      }
      final till = statuses.singleWhere((s) => s.process.key == 'membershipCommerce');
      final pricing = till.subprocesses.singleWhere((s) => s.subprocess.key == 'pricing');
      expect(pricing.off, isEmpty);
      expect(till.activeSubprocessCount, greaterThan(0));
    });

    test('is not in the process\'s switch-on preview', () {
      final plan = planProcessChange(
        raw: raw.difference({WorkspaceFeature.tillCategories}),
        subprocessKeys: const ['pricing'],
        activate: true,
        internal: hidden,
      );
      expect(plan.written, isNot(contains(WorkspaceFeature.counterTseDe)));
    });

    test('the switches and the processes count the same features', () {
      final switches = {
        for (final e in featureManifest.values)
          if (!hidden.containsKey(e.feature)) e.feature,
      };
      final counted = {
        for (final status in processStatuses(raw, internal: hidden))
          for (final sub in status.subprocesses) ...[...sub.enabled, ...sub.off, for (final h in sub.heldBack) h.feature],
      };
      expect(counted, switches);
    });

    test('one stored on stays listed, so it can be switched off', () {
      expect(notSelectableIn('FR', {...raw, WorkspaceFeature.counterTseDe}), isNot(contains(WorkspaceFeature.counterTseDe)));
      expect(notSelectableIn('DE', raw), isNot(contains(WorkspaceFeature.counterTseDe)));
    });
  });
}
