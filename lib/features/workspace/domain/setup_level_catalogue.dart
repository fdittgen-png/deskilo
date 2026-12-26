// SPDX-License-Identifier: AGPL-3.0-or-later
//
// ADR 0047 §3 — the server's copy of the levels and the presets.
// An assistant previews and applies levels through the database, so the
// database reads the same table the app does: `tool/build_setup_steps.dart`
// prints this statement, and the migration that defines
// `setup_level_catalogue()` carries it unchanged
// (`test/lint/setup_levels_contract_test.dart`).
import 'dart:convert';

import 'setup_levels.dart';
import 'workspace_feature.dart';
import 'workspace_process.dart';

/// The levels and presets as JSON: processes in guide order, levels lowest
/// first, each level's features in registry order by their stored key. What no
/// level switches on yet ([notOfferedYet]) stands under `ends`: a lower level
/// still switches it off where a business has it on, as in the app.
Map<String, Object?> _setupLevelCatalogue() => {
  'processes': [
    for (final process in SetupProcess.values)
      {
        'process': process.name,
        'levels': [
          for (final level in setupLevels[process]!)
            {
              'level': level.id,
              // the level's own features only, as in the app; the additions stand beside the levels
              'features': [
                for (final f in WorkspaceFeature.values)
                  if (level.features.contains(f) && !notOfferedYet.containsKey(f)) f.dbKey,
              ],
              if (level.features.any(notOfferedYet.containsKey))
                'ends': [
                  for (final f in WorkspaceFeature.values)
                    if (level.features.contains(f) && notOfferedYet.containsKey(f)) f.dbKey,
                ],
              'needs': [
                for (final MapEntry(key: needed, value: minimum)
                    in level.needs.entries)
                  {'process': needed.name, 'level': minimum},
              ],
            },
        ],
      },
  ],
  'catalogue_version': setupAdditionsCatalogueVersion,
  'additions': _additionsJson(),
  'presets': _presetsJson(),
};

/// #3704 -- the additions, each with its process, the level it needs, the feature that stands in for that level (only
/// where one does), whether it is for places (only where it is) and its features by stored key.
List<Object?> _additionsJson() => [
  for (final a in setupAdditions)
    {
      'addition': a.id,
      'process': a.process.name,
      'needs': a.needs,
      if (a.orFeature case final f?) 'or_feature': f.dbKey,
      if (a.forPlaces) 'for_places': true,
      'features': [
        for (final f in WorkspaceFeature.values)
          if (a.features.contains(f)) f.dbKey,
      ],
    },
];

/// The presets, each with its levels and the additions it switches on. What a business without places leaves out is
/// decided by the reader, from `for_places`.
List<Object?> _presetsJson() => [
    for (final preset in SetupPreset.values)
      {
        'preset': preset.name,
        'levels': [
          for (final process in SetupProcess.values)
            if (setupPresets[preset]![process] case final level?)
              {'process': process.name, 'level': level},
        ],
        'additions': [
          for (final a in setupAdditions)
            if (setupPresetAdditions[preset]!.contains(a.id)) a.id,
        ],
      },
  ];

/// The statement a migration carries verbatim.
String setupLevelCatalogueSql() =>
    '''
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $_fn
  select $_json${jsonEncode(_setupLevelCatalogue())}$_json::jsonb;
$_fn;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;''';

// The SQL dollar-quotes, kept out of interpolation.
const _fn = r'$fn$';
const _json = r'$json$';
