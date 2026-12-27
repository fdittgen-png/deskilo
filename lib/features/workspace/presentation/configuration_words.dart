// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for the rows of a saved configuration: what a part, a row and a field are called, and why a row did not
// arrive or stays as it is. Read by the preview, by the answer after it and by the save.
import '../../../core/failure/problem_report.dart';
import '../../../core/navigation/routes.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/configuration_refusal.dart';
import '../domain/deployment.dart';
import '../domain/template_preview.dart';
import 'business_kind_names.dart';
import 'settings_labels.dart';
import 'widgets/deployment_preview_task.dart';

/// What the field [wire] of a configuration is called on the pages; one without a word of its own is "another detail".
String configurationFieldName(AppLocalizations l10n, String wire) => switch (wire) {
  'name' || 'label' || 'code' => l10n.servicesName,
  'description' => l10n.servicesDescription,
  'price' || 'price_cents' || 'price_minor' => l10n.servicesPrice,
  'vat_rate' => l10n.vatServiceRate,
  'duration_minutes' => l10n.planDurationLabel,
  'capacity' || 'usual_capacity' || 'session_max_places' => l10n.sessionTimetableCapacity,
  'activity' || 'activities' => l10n.deployEntityActivities,
  'service' => l10n.servicesTitle,
  'rooms' => l10n.setupStepTitleSessionRooms,
  'sessions' => l10n.sessionProductSessions,
  'covers' => l10n.configurationFieldCovers,
  _ => l10n.configurationFieldOther,
};

/// The name a person knows for the row [name] of the part [entity]: a setting and a kind of business have words of
/// their own, any other row carries its name.
String configurationRowName(AppLocalizations l10n, String entity, String name) =>
    switch (DeploymentEntity.fromWire(entity)) {
      DeploymentEntity.businessKinds => businessKindLabel(l10n, name) ?? name,
      DeploymentEntity.businessSettings => settingLabel(l10n, name),
      _ => name,
    };

/// The sentence for a row that asks for a look before the configuration is applied.
String configurationRowSentence(AppLocalizations l10n, TemplateRowNote note) {
  final part = deploymentEntityName(l10n, note.entity);
  final name = configurationRowName(l10n, note.entity, note.name);
  return switch (note.reason) {
    TemplateRowReason.clash => l10n.configurationRowClash(part, name),
    TemplateRowReason.changedHere => l10n.configurationRowChangedHere(
      part,
      name,
      {for (final f in note.fields) configurationFieldName(l10n, f)}.join(', '),
    ),
    TemplateRowReason.keptHere => l10n.configurationRowKeptHere(part),
    TemplateRowReason.unknown => l10n.configurationRowOther(part, name),
  };
}

/// What stands over the rows left out for [code].
String configurationReasonTitle(AppLocalizations l10n, ConfigurationRefusalCode code) => switch (code) {
  ConfigurationRefusalCode.clash => l10n.configurationLeftClash,
  ConfigurationRefusalCode.changedHere => l10n.configurationLeftChangedHere,
  ConfigurationRefusalCode.keptHere => l10n.configurationLeftKeptHere,
  ConfigurationRefusalCode.unknownHere => l10n.configurationLeftUnknownHere,
  ConfigurationRefusalCode.currency => l10n.configurationLeftCurrency,
  ConfigurationRefusalCode.price => l10n.configurationLeftPrice,
  ConfigurationRefusalCode.country || ConfigurationRefusalCode.vatRate => l10n.configurationLeftVatRate,
  ConfigurationRefusalCode.unlinked => l10n.configurationLeftUnlinked,
  ConfigurationRefusalCode.feature => l10n.configurationLeftFeature,
  ConfigurationRefusalCode.permission => l10n.configurationLeftPermission,
  ConfigurationRefusalCode.value => l10n.configurationLeftValue,
  ConfigurationRefusalCode.notCarried => l10n.configurationLeftNotCarried,
  ConfigurationRefusalCode.unknown => causeUnknown(l10n, l10n.configurationLeftOther),
};

/// Where the rows of the part [entity] left out for [code] are completed; null where nothing is to be done.
String? _completedAt(ConfigurationRefusalCode code, String entity) => switch (code) {
  ConfigurationRefusalCode.currency ||
  ConfigurationRefusalCode.price ||
  ConfigurationRefusalCode.vatRate ||
  ConfigurationRefusalCode.unlinked => switch (DeploymentEntity.fromWire(entity)) {
    DeploymentEntity.services || DeploymentEntity.activities => Routes.services,
    DeploymentEntity.passes => Routes.sessionProducts,
    _ => null,
  },
  _ => null,
};

/// The rows of [refused] as they are named under their reason: "Services: Yoga, Pilates", a field in brackets where
/// only that field stayed out, and the part alone where the server names no row. Each with the page where it is
/// completed, or null.
List<({String text, String? route})> configurationLeftRows(AppLocalizations l10n, List<ConfigurationRefusal> refused) {
  final names = <String, Set<String>>{};
  for (final r in refused) {
    final rows = names.putIfAbsent(r.entity, () => {});
    if (r.name.isEmpty || r.entity == DeploymentEntity.setupAnswers.wire) continue;
    final name = configurationRowName(l10n, r.entity, r.name);
    final onlyField = r.code == ConfigurationRefusalCode.changedHere || r.code == ConfigurationRefusalCode.unlinked;
    rows.add(onlyField && r.field.isNotEmpty ? '$name (${configurationFieldName(l10n, r.field)})' : name);
  }
  return [
    for (final MapEntry(key: entity, value: rows) in names.entries)
      (
        text: [deploymentEntityName(l10n, entity), if (rows.isNotEmpty) rows.join(', ')].join(': '),
        route: _completedAt(refused.first.code, entity),
      ),
  ];
}

/// Where a save was refused for a name, an address, a number or an account: [table] and [field] as the server names
/// them, in the words of the sheet for its own fields and of the part for a row.
String configurationNamesAPerson(AppLocalizations l10n, ({String table, String field}) where) {
  if (where.table == 'template') {
    return l10n.configurationNamesAPersonHere(switch (where.field) {
      'name' => l10n.librarySaveName,
      'tags' => l10n.librarySaveTags,
      _ => l10n.librarySaveDescription,
    });
  }
  final part = switch (where.table) {
    'workspace_units' => DeploymentEntity.units.wire,
    'session_rooms' => DeploymentEntity.classRooms.wire,
    'service_categories' => DeploymentEntity.activities.wire,
    'session_entitlement_products' => DeploymentEntity.passes.wire,
    final table => table,
  };
  return l10n.configurationNamesAPerson(deploymentEntityName(l10n, part), configurationFieldName(l10n, where.field));
}
