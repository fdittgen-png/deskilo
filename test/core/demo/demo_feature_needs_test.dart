// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every example of the Demo that has a function on has what it needs on, and so has every kind of business it proposes: a
// visitor never meets a function that is chosen and does nothing.
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// The functions with needs that [flags] switch on, each with the needs they leave off.
List<String> _lacking(Map<String, dynamic> flags) {
  final raw = resolveEnabledFeatures(flags);
  return [
    for (final entry in featureManifest.values)
      if (raw.contains(entry.feature))
        for (final need in entry.alsoNeeds)
          if (!raw.contains(need)) '${entry.feature.name} without ${need.name}',
  ];
}

void main() {
  test('every business of the Demo has the needs of its functions on', () {
    final fixture = DemoFixture.build();
    var seen = 0;
    for (final key in DemoSpaceKey.values) {
      for (final business in fixture.space(key).workspaces.workspaces) {
        seen++;
        expect(_lacking(business.featureFlags), isEmpty, reason: '${key.name}: ${business.name}');
        expect(featuresWithoutNeeds(business.featureFlags), isEmpty, reason: business.name);
      }
    }
    expect(seen, greaterThan(3));
  });

  test('every kind of business proposes a function with its needs', () {
    for (final kind in KnownBusinessKind.values) {
      expect(_lacking(demoKindProfile(kind.code)), isEmpty, reason: kind.code);
    }
  });
}
