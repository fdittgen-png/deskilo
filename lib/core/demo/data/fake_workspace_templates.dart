// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of WorkspaceTemplates: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/features/workspace/domain/template_inspection.dart';
import 'package:deskilo/features/workspace/domain/template_outline.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/domain/template_publication.dart';
import 'package:deskilo/features/workspace/domain/template_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../demo_names.dart';
import 'demo_feature_gate.dart';
import 'demo_ready_templates.g.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';
import 'template_search_repository.dart';

mixin FakeWorkspaceTemplates on FakeWorkspaceState
    implements TemplateRepository {
  @override
  Future<List<WorkspaceTemplate>> fetchWorkspaceTemplates() async =>
      List.of(templates);
  // #1656 next apply's report

  @override
  Future<TemplateApplyResult> applyWorkspaceTemplate(
    String workspaceId,
    String templateId, {
    List<String>? groups,
    int? expectedVersion,
    String? requestId,
  }) async {
    if (!templates.any((t) => t.id == templateId)) {
      throw Exception('unknown template');
    }
    appliedTemplates.add((
      workspaceId: workspaceId,
      templateId: templateId,
      groups: groups,
    ));
    final ready = demoConfiguration(templateId, readerLanguage());
    if (ready != null && (groups == null || groups.contains(TemplateGroup.pricingCredits.wire))) {
      final answer = await keepConfiguration?.call(workspaceId, ready);
      if (answer != null) return _left[workspaceId] = answer;
    }
    return _answerOf(templateId, groups);
  }

  /// Writes a ready-made configuration into the business it is applied to, and answers what the Demo has no place for or
  /// no price of; null: it is only noted that it was applied.
  Future<TemplateApplyResult> Function(String workspaceId, StoredConfiguration configuration)? keepConfiguration;

  /// The language whoever looks reads the app in.
  String Function() readerLanguage = () => DemoNames.language;

  /// The last answer to applying a configuration, by business.
  final _left = <String, TemplateApplyResult>{};

  /// The rows of a configuration that stay as they are here, by its id, as the server lists them.
  final _stays = <String, List<Map<String, Object?>>>{};

  /// Lets the preview of [templateId] name [items], rows that stay as they are here, among its prices; the answer after
  /// applying says the same.
  void seedRowsThatStay(String templateId, List<Map<String, Object?>> items) {
    final counts = templates.firstWhere((t) => t.id == templateId).counts;
    _stays[templateId] = items;
    templatePreviews[templateId] = TemplatePreview.fromJson({
      'compatibility': 'supported',
      'groups': [
        {
          'group': TemplateGroup.space.wire,
          'state': 'new',
          'items': List.filled(counts.seats + counts.desks + counts.levels, const {'op': 'add'}),
        },
        {'group': TemplateGroup.pricingCredits.wire, 'state': 'change', 'items': items},
      ],
    });
  }

  /// The answer to applying the [groups] of [templateId]: a seeded one, or the rows its preview said stay.
  TemplateApplyResult _answerOf(String templateId, List<String>? groups) {
    final items = groups == null || groups.contains(TemplateGroup.pricingCredits.wire) ? _stays[templateId] : null;
    if (items == null || templateApplyResult.refused.isNotEmpty) return templateApplyResult;
    return TemplateApplyResult.fromResult({
      'refused': [
        for (final i in items)
          for (final field in (i['fields'] as List?) ?? const [''])
            {'entity': i['entity'], 'code': i['reason'], 'name': i['key'], 'field': field},
      ],
    });
  }

  @override
  Future<TemplateApplyResult> leftOutOf(String workspaceId) async =>
      _left[workspaceId] != null
          ? _left[workspaceId]!
          : createRequests.any((r) => r.templateId != null) || appliedTemplates.any((a) => a.workspaceId == workspaceId)
          ? templateApplyResult
          : const TemplateApplyResult();

  @override
  Future<TemplatePublication> templatePublicationPreview(
    String workspaceId, {
    List<String>? groups,
  }) async {
    if (groups == null) return publication;
    return TemplatePublication(
      published: [
        for (final p in publication.published)
          if (groups.contains(p.group.wire)) p,
      ],
      neverPublished: publication.neverPublished,
      planNames: groups.contains('space') ? publication.planNames : const [],
    );
  }

  @override
  Future<TemplatePreview> previewWorkspaceTemplate(
    String workspaceId,
    String templateId, {
    List<String>? groups,
  }) async {
    final set = templatePreviews[templateId];
    if (set != null) return set;
    final t = templates.firstWhere(
      (x) => x.id == templateId,
      orElse: () => throw Exception('unknown template'),
    );
    return TemplatePreview(
      compatibility: TemplateCompatibility.supported,
      groups: [
        if (t.entities.contains('floor_plan'))
          TemplateGroupPreview(
            group: TemplateGroup.space,
            wire: 'space',
            state: TemplateGroupState.isNew,
            itemCount: t.counts.seats + t.counts.desks + t.counts.levels,
          ),
      ],
    );
  }

  @override
  Future<TemplateInspection> inspectWorkspaceTemplate(String templateId) async {
    final set = templateInspections[templateId];
    if (set != null) return set;
    final t = templates.firstWhere(
      (x) => x.id == templateId,
      orElse: () => throw Exception('unknown template'),
    );
    if (demoConfiguration(templateId, readerLanguage()) case final ready?) return inspectionOfStored(t, ready);
    // A seeded outline refusal (#1303 tests) refuses here too.
    final outline = await workspaceTemplateOutline(templateId);
    return TemplateInspection(
      templateId: t.id,
      key: t.key,
      name: t.name,
      entities: t.entities,
      status: TemplateInspectionStatus.ok,
      profile: t.carriesConfiguration
          ? TemplateProfile.partial
          : TemplateProfile.legacy,
      compatibility: outline.compatibility,
      outline: outline,
    );
  }

  @override
  Future<TemplateOutline> workspaceTemplateOutline(String templateId) async {
    final set = templateOutlines[templateId];
    if (set != null) return set;
    final t = templates.firstWhere(
      (x) => x.id == templateId,
      orElse: () => throw Exception('unknown template'),
    );
    return TemplateOutline(
      compatibility: TemplateCompatibility.supported,
      groups: [if (t.entities.contains('floor_plan')) TemplateGroup.space],
    );
  }

  /// Takes the configuration [key] of [workspaceId] out of the library and answers its version; 0 where there is none.
  int _takeOut(String workspaceId, String key) {
    final before = templates.where((t) => t.ownerWorkspaceId == workspaceId && t.key == key).firstOrNull;
    templates.remove(before);
    return before?.templateVersion ?? 0;
  }

  @override
  Future<String> saveWorkspaceAsTemplate(
    String workspaceId, {
    required String key,
    required String name,
    String description = '',
    TemplateVisibility visibility = TemplateVisibility.private,
    List<String> tags = const [],
    List<String>? groups,
    String? requestId,
  }) async {
    // #1658 — the same request again is a retry, not a second publication.
    final args = '$key|$name|$description|${visibility.name}|$tags|$groups';
    if (publishRequests[requestId] case final prior?) {
      if (prior.args != args) throw const TemplatePublishConflict();
      return prior.id;
    }
    demoRequireFeature(this, WorkspaceFeature.workspaceLibrary, workspaceId: workspaceId, ownerOnly: true);
    savedTemplateGroups.add(groups);
    if (visibility == TemplateVisibility.builtin) {
      throw Exception('a workspace cannot publish a builtin template');
    }
    final version = _takeOut(workspaceId, key) + 1;
    final id = 'tpl-$key';
    templates.add(
      WorkspaceTemplate(
        id: id,
        key: key,
        name: name,
        description: description,
        visibility: visibility,
        ownerWorkspaceId: workspaceId,
        templateVersion: version,
        tags: tags,
        floorPlan: const <Object?>[
          <String, Object?>{'name': 'Snapshot', 'offices': <Object?>[]},
        ],
      ),
    );
    if (requestId != null) publishRequests[requestId] = (args: args, id: id);
    if (loseNextPublishResponse) {
      loseNextPublishResponse = false;
      throw Exception('ClientException: Connection reset');
    }
    return id;
  }

  @override
  Future<void> setWorkspaceTemplateVisibility(
    String templateId,
    TemplateVisibility visibility,
  ) async {
    final i = templates.indexWhere((t) => t.id == templateId);
    if (i < 0) throw Exception('unknown template');
    final t = templates[i];
    // showing it to fewer people always works
    if (visibility.index > t.visibility.index) {
      demoRequireFeature(this, WorkspaceFeature.workspaceLibrary, workspaceId: t.ownerWorkspaceId, ownerOnly: true);
    }
    templates[i] = WorkspaceTemplate(
      id: t.id,
      key: t.key,
      name: t.name,
      description: t.description,
      visibility: visibility,
      ownerWorkspaceId: t.ownerWorkspaceId,
      templateVersion: t.templateVersion,
      tags: t.tags,
      floorPlan: t.floorPlan,
    );
  }

  @override
  Future<void> deleteWorkspaceTemplate(String templateId) async {
    templates.removeWhere((t) => t.id == templateId);
    templateGrants.remove(templateId);
  }

  @override
  Future<void> grantWorkspaceTemplate(String templateId, String email) async {
    demoRequireFeature(this, WorkspaceFeature.workspaceLibrary,
        workspaceId: templates.where((t) => t.id == templateId).firstOrNull?.ownerWorkspaceId, ownerOnly: true);
    final list = templateGrants.putIfAbsent(templateId, () => []);
    final e = email.trim().toLowerCase();
    if (!list.contains(e)) list.add(e);
  }

  @override
  Future<void> revokeWorkspaceTemplateGrant(
    String templateId,
    String email,
  ) async {
    templateGrants[templateId]?.remove(email.trim().toLowerCase());
  }

  @override
  Future<List<String>> workspaceTemplateGrantees(String templateId) async =>
      List.of(templateGrants[templateId] ?? const []);
}

/// The configurations themselves.
final List<WorkspaceTemplate> _demoReadyMade = [
  for (final json in demoReadyTemplates)
    if (jsonDecode(json) case final Map<String, Object?> row)
      WorkspaceTemplate.fromRow({...row, 'id': 'tpl-${row['key']}'}),
];

/// The ready-made configuration with the id [templateId], read in [language]; null when it is none of them.
StoredConfiguration? demoConfiguration(String templateId, String language) {
  for (final json in demoReadyTemplates) {
    if (jsonDecode(json) case final Map<String, Object?> row when 'tpl-${row['key']}' == templateId) {
      return StoredConfiguration(templateId, row, language);
    }
  }
  return null;
}

/// Puts the ready-made configurations into what the Demo holds.
extension ReadyMadeInDemo on FakeWorkspaceState {
  /// Adds them, each with what it holds and what applying it would do, and says of the small plan that it is
  /// meant for a coworking space, as the server does. A second call changes nothing.
  void seedReadyMade() {
    final list = templates;
    if (list.any((t) => t.id == _demoReadyMade.first.id)) return;
    for (final (i, t) in list.indexed.toList()) {
      if (t.key != BuiltinTemplate.tiny.key || t.kinds.isNotEmpty) continue;
      list[i] = WorkspaceTemplate(
        id: t.id,
        key: t.key,
        name: t.name,
        description: t.description,
        visibility: t.visibility,
        floorPlan: t.floorPlan,
        templateVersion: t.templateVersion,
        kinds: const ['coworking'],
      );
    }
    for (final t in _demoReadyMade) {
      list.add(t);
      templatePreviews[t.id] = TemplatePreview(
        compatibility: TemplateCompatibility.supported,
        groups: [
          TemplateGroupPreview(
            group: TemplateGroup.pricingCredits,
            wire: TemplateGroup.pricingCredits.wire,
            state: TemplateGroupState.isNew,
            itemCount: _demoTables(t).values.fold(0, (sum, rows) => sum + rows.length),
            arrives: t.contents,
          ),
        ],
      );
    }
  }
}

/// The rows of [t] by table.
Map<String, List<Map<String, Object?>>> _demoTables(WorkspaceTemplate t) => configurationTables(t.configuration);

/// The fields of [t], each with its value as [ready] says it, the keys that tie its rows together too, as the server
/// answers them.
@visibleForTesting
TemplateInspection inspectionOfStored(WorkspaceTemplate t, StoredConfiguration ready) {
  final fields = <TemplateFieldRecord>[];
  void add(String path, String id, Object? value) {
    fields.add(TemplateFieldRecord(path: path, id: id, value: value, disposition: TemplateFieldDisposition.present));
  }

  void walk(String path, String id, Object? value) {
    if (value is Map) return value.forEach((key, inner) => walk('$path.$key', '$id.$key', inner));
    add(path, id, value);
  }

  final configuration = ready.configuration;
  walk('workspace', 'workspace', configuration['workspace']);
  if (configuration['holidays'] case final holidays?) walk('holidays', 'template.holidays', holidays);
  for (final MapEntry(key: table, value: rows) in ready.tables.entries) {
    for (final (index, row) in rows.indexed) {
      final name = row['name'] ?? row['label'] ?? row['code'] ?? index;
      row.forEach(
        (column, value) => add('tables.$table[$name].$column', 'tables.$table[].$column', value),
      );
    }
  }
  return TemplateInspection(
    templateId: t.id,
    key: t.key,
    name: ready.name,
    entities: t.entities,
    status: TemplateInspectionStatus.ok,
    profile: TemplateProfile.partial,
    compatibility: TemplateCompatibility.supported,
    fields: fields,
    outline: const TemplateOutline(
      compatibility: TemplateCompatibility.supported,
      groups: [TemplateGroup.pricingCredits],
    ),
  );
}

/// Whom configurations are shared with in the Demo: one linked business and one organisation to choose, and one
/// configuration that has a newer version than the one the business used.
class FakeTemplateSharing implements TemplateSharingRepository {
  FakeTemplateSharing({
    required this.source,
    this.applied = _nothing,
    this.require = _allowed,
    this.usedBefore = const {},
    List<TemplateShareTarget> linked = const [],
    this.organisation,
  }) : linked = [...linked];

  static Iterable<String> _nothing(String workspaceId) => const [];
  static void _allowed(String templateId) {}

  /// The configurations there are.
  final List<WorkspaceTemplate> Function() source;

  /// The configurations a business applied since the start.
  final Iterable<String> Function(String workspaceId) applied;

  /// Refuses where the library is switched off, as the server does.
  final void Function(String templateId) require;

  /// The version of a configuration that was in use before, by its id.
  final Map<String, int> usedBefore;

  /// The businesses with a standing link; one taken out has ended its link.
  final List<TemplateShareTarget> linked;
  final TemplateShareTarget? organisation;

  /// What was given, by configuration.
  final Map<String, List<({TemplateShareTarget target, bool organisation})>> given = {};

  /// What the next read fails with, for a test of the failure.
  Exception? failure;

  @override
  Future<List<NewerTemplateVersion>> newerVersions(String workspaceId) async {
    if (failure case final error?) throw error;
    final since = applied(workspaceId).toSet();
    return [
      for (final t in source())
        if (usedBefore[t.id] case final used? when used < t.templateVersion && !since.contains(t.id))
          NewerTemplateVersion(templateId: t.id, name: t.name, used: used, version: t.templateVersion),
    ];
  }

  @override
  Future<TemplateAudiences> audiences(String templateId) async {
    if (failure case final error?) throw error;
    final here = given[templateId] ?? const [];
    bool has(TemplateShareTarget target) => here.any((g) => g.target.id == target.id);
    return TemplateAudiences(
      given: [
        for (final g in here)
          TemplateAudience(
            id: 'given-${g.target.id}',
            organisation: g.organisation,
            name: g.target.name,
            holds: g.organisation || linked.any((l) => l.id == g.target.id),
          ),
      ],
      businesses: [for (final l in linked) if (!has(l)) l],
      organisation: organisation == null || has(organisation!) ? null : organisation,
    );
  }

  @override
  Future<void> shareWithBusiness(String templateId, String workspaceId) async {
    require(templateId);
    final target = linked.where((l) => l.id == workspaceId).firstOrNull;
    if (target == null) throw StateError('unknown business');
    (given[templateId] ??= []).add((target: target, organisation: false));
  }

  @override
  Future<void> shareWithOrganisation(String templateId, String organisationId) async {
    require(templateId);
    final target = organisation;
    if (target == null || target.id != organisationId) throw StateError('unknown organisation');
    (given[templateId] ??= []).add((target: target, organisation: true));
  }

  @override
  Future<void> withdraw(String templateId, String audienceId) async =>
      given[templateId]?.removeWhere((g) => 'given-${g.target.id}' == audienceId);
}

/// The search of the Demo, over the configurations [state] holds and nothing else.
FakeTemplateSearchRepository demoTemplateSearch(FakeWorkspaceState state) =>
    FakeTemplateSearchRepository(source: () => state.templates);

/// The sharing of the Demo over what [state] holds: the small space was used before in its first version, a coffee
/// roaster is linked, and the business has a second house.
FakeTemplateSharing demoTemplateSharing(FakeWorkspaceState state) => FakeTemplateSharing(
  source: () => state.templates,
  applied: (workspaceId) => [
    for (final a in state.appliedTemplates)
      if (a.workspaceId == workspaceId) a.templateId,
  ],
  require: (templateId) => demoRequireFeature(
    state,
    WorkspaceFeature.workspaceLibrary,
    workspaceId: state.templates.where((t) => t.id == templateId).firstOrNull?.ownerWorkspaceId,
    ownerOnly: true,
  ),
  usedBefore: const {'tpl-tiny': 1},
  linked: const [(id: 'demo-linked-roaster', name: 'Rösterei Nord')],
  organisation: (id: 'demo-organisation', name: 'Atelier & Co'),
);
