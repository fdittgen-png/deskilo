// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A function that needs a second one beside its parent is off while that one is off: read, switched, and asked upwards.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:deskilo/features/workspace/application/feature_switch.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lint/lint_sources.dart';

const _passes = WorkspaceFeature.sessionPasses;
const _invoices = WorkspaceFeature.standaloneInvoicing;
const _creditNotes = WorkspaceFeature.invoiceCreditNotes;

/// The stored switches with [feature] and all it needs on, but for [off].
Set<WorkspaceFeature> _allFor(WorkspaceFeature feature, {Set<WorkspaceFeature> off = const {}}) =>
    {...resolveEnabledFeatures(const {}), feature, ...requirementChain(feature)}.difference(off);

/// How many sets of switches the app and the server are compared on.
const _sets = 20;

/// Whether a coin with [inSixteen] chances of 16 falls on "on" for [key] in the set [set]: fixed, and worked out by the
/// database test in the same way, so that no list of switches has to be written down.
bool _falls(int set, String key, int inSixteen) =>
    int.parse(md5.convert(utf8.encode('$set:$key')).toString().substring(0, 1), radix: 16) < inSixteen;

/// The stored switches of the set [set]: every function chosen on or off, and some marks beside them.
Map<String, dynamic> _switchesOf(int set) => {
  for (final f in featureManifest.keys) ...{
    f.dbKey: _falls(set, f.dbKey, 10 + set % 6),
    '${f.dbKey}$featureWithoutNeedsSuffix': _falls(set, '${f.dbKey}$featureWithoutNeedsSuffix', 4),
  },
};

/// For every function the sets it is on in, a bit for each, as five hexadecimal digits.
Map<String, String> _answers() {
  final on = [
    for (var set = 0; set < _sets; set++)
      effectiveFeatures(resolveEnabledFeatures(_switchesOf(set)), withoutNeeds: featuresWithoutNeeds(_switchesOf(set))),
  ];
  return {
    for (final f in featureManifest.keys)
      f.dbKey: [
        for (final (set, works) in on.indexed)
          if (works.contains(f)) 1 << set,
      ].fold(0, (sum, bit) => sum + bit).toRadixString(16).padLeft(5, '0'),
  };
}

void main() {
  group('a function and its second need', () {
    test('passes without invoices are off', () {
      final on = {..._allFor(_passes), _invoices, _creditNotes, ...requirementChain(_invoices)};
      expect(effectiveFeatures(on), contains(_passes));
      expect(effectiveFeatures(on.difference({_invoices})), isNot(contains(_passes)));
      expect(effectiveFeatures(on.difference({_creditNotes})), isNot(contains(_passes)));
    });

    test('a need is asked with what it needs itself', () {
      final chain = requirementChain(_passes);
      for (final above in requirementChain(_invoices)) {
        expect(chain, contains(above));
        expect(effectiveFeatures(_allFor(_passes, off: {above})), isNot(contains(_passes)), reason: above.name);
      }
    });

    test('every function of the registry is on with all it needs, and off without any one of them', () {
      for (final feature in featureManifest.keys) {
        final all = {feature, ...requirementChain(feature)};
        expect(effectiveFeatures(all), contains(feature), reason: feature.name);
        for (final need in requirementChain(feature)) {
          expect(effectiveFeatures(all.difference({need})), isNot(contains(feature)),
              reason: '${feature.name} without ${need.name}');
        }
      }
    });
  });

  group('the chain', () {
    test('the parent and the needs come first, each once, never the function itself', () {
      final chain = requirementChain(_passes);
      expect(chain.take(3), [WorkspaceFeature.sessions, _invoices, _creditNotes]);
      for (final feature in featureManifest.keys) {
        final all = requirementChain(feature);
        expect(all.toSet(), hasLength(all.length), reason: feature.name);
        expect(all, isNot(contains(feature)), reason: feature.name);
      }
    });

    test('what waits for a function is the same chain read downwards', () {
      expect(dependentFeatures(_invoices), containsAll([_passes, WorkspaceFeature.salesOrders]));
      expect(dependentFeatures(WorkspaceFeature.purchases), contains(WorkspaceFeature.stockReceiving));
    });
  });

  group('a switch', () {
    test('on brings the needs with it, in one write', () {
      final raw = resolveEnabledFeatures(const {}).difference({_invoices, _creditNotes});
      final plan = planFeatureSwitch(raw: raw, feature: _passes, value: true);
      expect(plan.alsoOn, containsAll([WorkspaceFeature.sessions, _invoices, _creditNotes]));
      expect(plan.flags, containsPair('sessionPasses', true));
      expect(plan.flags, containsPair('standaloneInvoicing', true));
      expect(plan.flags, containsPair('invoiceCreditNotes', true));
    });

    test('off names what waits for a need, and leaves its switch', () {
      final plan = planFeatureSwitch(raw: _allFor(_passes), feature: _creditNotes, value: false);
      expect(plan.waiting, contains(_passes));
      expect(plan.flags, {'invoiceCreditNotes': false});
    });
  });

  group('an installation that knows no needs', () {
    final flags = {
      for (final f in _allFor(_passes)) f.dbKey: true,
      _invoices.dbKey: false,
    };
    bool on(int? schema) => effectiveFeatures(
      resolveEnabledFeatures(flags),
      schema: schema,
      withoutNeeds: needsLeftOut(flags, schema),
    ).contains(_passes);

    test('with an older schema, or one nobody has read, the app does not ask for them', () {
      expect(on(featureNeedsSince - 1), isTrue);
      expect(on(null), isTrue);
      expect(on(featureNeedsSince), isFalse);
    });

    test('the number is the one of the migration that brings the needs', () {
      final brings = [
        for (final f in sqlFiles('supabase/migrations'))
          if (RegExp(r'feature_registry_entries add column also_needs').hasMatch(f.readAsStringSync()))
            f.uri.pathSegments.last.substring(0, 4),
      ];
      expect(brings, ['$featureNeedsSince']);
    });
  });

  group('the mark of a business that was at work without a need', () {
    final flags = {
      for (final f in _allFor(_passes)) f.dbKey: true,
      _invoices.dbKey: false,
      'sessionPassesWithoutNeeds': true,
    };
    Set<WorkspaceFeature> on(Map<String, dynamic> flags) =>
        effectiveFeatures(resolveEnabledFeatures(flags), withoutNeeds: featuresWithoutNeeds(flags));

    test('leaves out the needs of this one function', () {
      expect(on(flags), contains(_passes));
      expect(on({...flags, 'sessionPassesWithoutNeeds': false}), isNot(contains(_passes)));
      expect(on({...flags, 'sessionPassesWithoutNeeds': 'true'}), isNot(contains(_passes)));
    });

    test('not its parent, and not the needs of others', () {
      expect(on({...flags, 'sessions': false}), isNot(contains(_passes)));
      expect(on({...flags, 'billingCustomers': true, 'salesOrders': true}),
          isNot(contains(WorkspaceFeature.salesOrders)));
    });

    test('is no function: nothing resolves it, nothing lists it', () {
      expect(resolveEnabledFeatures(flags).map((f) => f.dbKey), isNot(contains('sessionPassesWithoutNeeds')));
      expect(WorkspaceFeature.values.where((f) => f.dbKey.endsWith(featureWithoutNeedsSuffix)), isEmpty);
    });

    test('stays with the business: a file of its settings does not carry it', () {
      final xml = buildWorkspaceXml(
        workspace: Workspace(
          id: 'ws-1',
          name: 'Marked',
          countryCode: 'FR',
          currencyCode: 'EUR',
          timezone: 'Europe/Paris',
          inviteCode: 'ABC',
          featureFlags: flags,
        ),
        levels: const [],
      );
      expect(xml, contains('sessionPasses"'));
      expect(xml, isNot(contains(featureWithoutNeedsSuffix)));
    });

    test('its needs wait for nobody: switching a function on beneath it leaves them as they are', () {
      final marked = featuresWithoutNeeds(flags);
      expect(requirementChain(_passes, withoutNeeds: marked), isNot(contains(_invoices)));
      final off = planFeatureSwitch(
        raw: resolveEnabledFeatures(flags),
        feature: _creditNotes,
        value: false,
        withoutNeeds: marked,
      );
      expect(off.waiting, isNot(contains(_passes)));
    });
  });

  test('the app and the server have the same functions on for each of 20 sets of switches', () {
    // the server's half is run by the database test, over the same coins
    final server = sqlFiles('supabase/tests/database').singleWhere((f) => f.path.endsWith('_feature_also_needs.sql'));
    final said = {
      for (final m in RegExp(r'(\w+) ([0-9a-f]{5})\b').allMatches(server.readAsStringSync().split(r'$agreed$')[1]))
        m.group(1)!: m.group(2)!,
    };
    final app = _answers();
    // a function the table does not name yet is newer than it, and its lines are what the reason prints
    final different = [
      for (final MapEntry(:key, value: sets) in app.entries)
        if (said[key] case final before? when before != sets) '$key $sets',
      for (final key in said.keys)
        if (!app.containsKey(key)) '$key is no function',
    ];
    expect(different, isEmpty, reason: 'write these into ${server.path}:\n${different.join('\n')}');
    expect(said.length, greaterThanOrEqualTo(225));
    expect(said.values.toSet().length, greaterThan(225 ~/ 2), reason: 'the coins tell the functions apart');
  });
}
