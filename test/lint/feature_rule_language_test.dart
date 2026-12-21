// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §1) -- the dependency lint. The live schema (the feature manifest and the level catalogue the server
// carries, as the generator prints it) keeps to the grammar of ADR 0054; isolated fixtures show each refused shape.
// Questionnaire predicates, typed parameters and display text are not dependency declarations and never reach it.
import 'package:deskilo/features/workspace/domain/setup_level_catalogue.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feature_dependency_grammar.dart';

/// The longest chains today. Down only: a deeper chain is a design question first, a shorter one lowers these.
const _featureDepthCeiling = 5;
const _levelDepthCeiling = 1;

List<Map<String, Object?>> _liveFeatures() => [
  for (final MapEntry(key: feature, value: entry) in featureManifest.entries)
    {'feature': feature.dbKey, 'requires': entry.requires?.dbKey},
];

Map<String, Object?> _catalogue({
  List<Object?> needs = const [],
  Object? additionNeeds = 'invoices',
  Object? additionOrFeature,
  Map<String, Object?> extraLevel = const {},
  List<Object?> taxNeeds = const [
    {'process': 'money', 'level': 'invoices'},
  ],
}) => {
  'processes': [
    {
      'process': 'money',
      'levels': [
        {
          'level': 'statements',
          'features': ['a'],
          'needs': needs,
        },
        {
          'level': 'invoices',
          'features': ['b'],
          'needs': const <Object?>[],
        },
      ],
    },
    {
      'process': 'tax',
      'levels': [
        {
          'level': 'vat',
          'features': ['c'],
          'needs': taxNeeds,
          ...extraLevel,
        },
      ],
    },
  ],
  'additions': [
    {
      'addition': 'payment_reminders',
      'process': 'money',
      'needs': additionNeeds,
      'or_feature': ?additionOrFeature,
      'features': ['b'],
    },
  ],
};

const _fixtureFeatures = [
  {'feature': 'a', 'requires': null},
  {'feature': 'b', 'requires': 'a'},
  {'feature': 'c', 'requires': 'b'},
];

List<String> _problems({
  List<Map<String, Object?>> features = _fixtureFeatures,
  Map<String, Object?>? catalogue,
}) => checkDependencySchema(
  features: features,
  catalogue: catalogue ?? _catalogue(),
).problems;

void main() {
  test('the live manifest and level catalogue keep to the grammar, within the depth ceilings', () {
    final report = checkDependencySchema(
      features: _liveFeatures(),
      catalogue: catalogueOfStatement(setupLevelCatalogueSql()),
    );
    expect(report.problems, isEmpty, reason: report.problems.join('\n'));
    // ignore: avoid_print
    print(
      'dependency depth: features ${report.featureDepth}, levels ${report.levelDepth}',
    );
    expect(
      report.featureDepth,
      _featureDepthCeiling,
      reason:
          'the longest requires chain moved: deeper is a design question ($grammarDecision); shorter, '
          'lower _featureDepthCeiling to ${report.featureDepth}',
    );
    expect(
      report.levelDepth,
      _levelDepthCeiling,
      reason:
          'the longest chain of level needs moved: deeper is a design question; shorter, lower '
          '_levelDepthCeiling to ${report.levelDepth}',
    );
  });

  group('accepted', () {
    test('one parent per feature and conjunctive needs pass', () {
      expect(
        _problems(
          catalogue: _catalogue(
            taxNeeds: const [
              {'process': 'money', 'level': 'invoices'},
              {'process': 'money', 'level': 'statements'},
            ],
          ),
        ),
        isEmpty,
      );
    });

    test('an addition naming one known feature that stands in for its level', () {
      expect(_problems(catalogue: _catalogue(additionOrFeature: 'c')), isEmpty);
    });

    test('an identifier that reads like a choice is a name, not grammar', () {
      expect(
        _problems(
          features: const [
            {'feature': 'either_or_reminder', 'requires': null},
            {'feature': 'a', 'requires': 'either_or_reminder'},
            {'feature': 'b', 'requires': 'a'},
            {'feature': 'c', 'requires': 'b'},
          ],
        ),
        isEmpty,
      );
    });
  });

  group('refused, with the declaration named', () {
    test('a top-level alternative prerequisite', () {
      final problems = _problems(
        catalogue: _catalogue(
          taxNeeds: const [],
          extraLevel: const {
            'needs': {
              'anyOf': [
                {'process': 'money', 'level': 'invoices'},
              ],
            },
          },
        ),
      );
      expect(problems, [
        contains('level tax.vat.needs.anyOf: an alternative prerequisite'),
      ]);
    });

    test('a nested alternative prerequisite', () {
      final problems = _problems(
        catalogue: _catalogue(
          taxNeeds: const [
            {
              'oneOf': [
                {'process': 'money', 'level': 'invoices'},
              ],
            },
          ],
        ),
      );
      expect(problems, [
        contains('level tax.vat.needs[0].oneOf: an alternative prerequisite'),
      ]);
    });

    test('a second parent', () {
      final problems = _problems(
        features: const [
          {'feature': 'a', 'requires': null},
          {'feature': 'b', 'requires': null},
          {
            'feature': 'c',
            'requires': ['a', 'b'],
          },
        ],
      );
      expect(problems, [contains('feature c.requires: a second parent')]);
    });

    test('an alternative parent', () {
      final problems = _problems(
        features: const [
          {'feature': 'a', 'requires': null},
          {'feature': 'b', 'requires': null},
          {
            'feature': 'c',
            'requires': {
              'or': ['a', 'b'],
            },
          },
        ],
      );
      expect(problems, [
        contains('feature c.requires.or: an alternative prerequisite'),
      ]);
    });

    test('an unknown dependency operator', () {
      final problems = _problems(
        features: const [
          {'feature': 'a', 'requires': null},
          {'feature': 'b', 'requires': 'a', 'excludes': 'c'},
          {'feature': 'c', 'requires': 'b'},
        ],
      );
      expect(problems, [
        contains('feature b.excludes: unknown dependency operator'),
      ]);
    });

    test('an unknown target', () {
      expect(
        _problems(
          features: const [
            {'feature': 'a', 'requires': 'nowhere'},
            {'feature': 'b', 'requires': 'a'},
            {'feature': 'c', 'requires': 'b'},
          ],
        ),
        [contains('feature a.requires: unknown target "nowhere"')],
      );
      expect(_problems(catalogue: _catalogue(additionNeeds: 'platinum')), [
        contains(
          'addition payment_reminders.needs: unknown target "money.platinum"',
        ),
      ]);
      expect(
        _problems(
          catalogue: _catalogue(
            taxNeeds: const [
              {'process': 'money', 'level': 'platinum'},
            ],
          ),
        ),
        [contains('level tax.vat.needs[0]: unknown target "money.platinum"')],
      );
    });

    test('a stand-in feature that is not one known feature, or on a level', () {
      expect(_problems(catalogue: _catalogue(additionOrFeature: 'nowhere')), [
        contains('addition payment_reminders.or_feature: unknown target "nowhere"'),
      ]);
      expect(
        _problems(catalogue: _catalogue(additionOrFeature: const ['a', 'c'])),
        [contains('addition payment_reminders.or_feature: one feature stands in for the level, no more')],
      );
      expect(
        _problems(catalogue: _catalogue(extraLevel: const {'or_feature': 'a'})),
        [contains('level tax.vat.or_feature: unknown dependency operator')],
      );
    });

    test('a cycle, in the features and in the levels', () {
      expect(
        _problems(
          features: const [
            {'feature': 'a', 'requires': 'c'},
            {'feature': 'b', 'requires': 'a'},
            {'feature': 'c', 'requires': 'b'},
          ],
        ),
        contains(contains('a cycle closes here')),
      );
      expect(
        _problems(
          catalogue: _catalogue(
            needs: const [
              {'process': 'tax', 'level': 'vat'},
            ],
            taxNeeds: const [
              {'process': 'money', 'level': 'statements'},
            ],
          ),
        ),
        contains(contains('a cycle closes here')),
      );
    });
  });
}
