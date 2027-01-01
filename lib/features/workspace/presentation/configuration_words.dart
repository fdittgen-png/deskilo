// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for the rows of a saved configuration: what a part, a row and a field are called, and why a row did not
// arrive or stays as it is. Read by the preview, by the answer after it and by the save.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show NumberJournal;

import '../../../core/failure/problem_report.dart';
import '../../../core/l10n/number_journal_labels.dart';
import '../../../core/navigation/routes.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/configuration_field.dart';
import '../domain/configuration_refusal.dart';
import '../domain/deployment.dart';
import '../domain/template_preview.dart';
import 'business_kind_names.dart';
import 'settings_labels.dart';
import 'widgets/deployment_preview_task.dart';

/// What [field] is called on the pages; one without a word of its own is "another detail".
String configurationFieldName(AppLocalizations l10n, ConfigurationField field) => switch (field) {
  ConfigurationField.name => l10n.servicesName,
  ConfigurationField.description => l10n.servicesDescription,
  ConfigurationField.price => l10n.servicesPrice,
  ConfigurationField.vatRate => l10n.vatServiceRate,
  ConfigurationField.duration => l10n.planDurationLabel,
  ConfigurationField.places => l10n.sessionTimetableCapacity,
  ConfigurationField.activity => l10n.deployEntityActivities,
  ConfigurationField.service => l10n.servicesTitle,
  ConfigurationField.rooms => l10n.setupStepTitleSessionRooms,
  ConfigurationField.sessions => l10n.sessionProductSessions,
  ConfigurationField.covers => l10n.configurationFieldCovers,
  ConfigurationField.tags => l10n.librarySaveTags,
  ConfigurationField.vatStatus => l10n.legalSectionStatus,
  ConfigurationField.language => l10n.workspaceLanguageLabel,
  ConfigurationField.accessory => l10n.accessoriesTitle,
  ConfigurationField.unknown => l10n.configurationFieldOther,
};

/// The name a person knows for the row [name] of the part [entity]: a setting, a kind of business and a number series
/// have words of their own, any other row carries its name.
String _rowName(AppLocalizations l10n, String entity, String name) =>
    switch (DeploymentEntity.fromWire(entity)) {
      DeploymentEntity.businessKinds => businessKindLabel(l10n, name) ?? name,
      DeploymentEntity.businessSettings => settingLabel(l10n, name),
      DeploymentEntity.numberSequences => numberJournalLabel(l10n, NumberJournal.fromWire(name)),
      _ => name,
    };

/// The sentence for a row that asks for a look before the configuration is applied.
String configurationRowSentence(AppLocalizations l10n, TemplateRowNote note) {
  final part = deploymentEntityName(l10n, note.entity);
  final name = _rowName(l10n, note.entity, note.name);
  return switch (note.reason) {
    TemplateRowReason.clash => l10n.configurationRowClash(part, name),
    TemplateRowReason.changedHere => l10n.configurationRowChangedHere(
      part,
      name,
      {for (final f in note.fields) configurationFieldName(l10n, ConfigurationField.fromWire(f))}.join(', '),
    ),
    // of what a business says about itself the row names one thing, its place in VAT or its language
    TemplateRowReason.keptHere => l10n.configurationRowKeptHere(switch (ConfigurationField.fromWire(note.name)) {
      final ConfigurationField said when note.entity == DeploymentEntity.identity.wire && said != ConfigurationField.unknown =>
        configurationFieldName(l10n, said),
      _ => part,
    }),
    TemplateRowReason.numberDate => l10n.configurationRowNumberDate(part, name),
    TemplateRowReason.numberPair => l10n.configurationRowNumberPair(part, name),
    TemplateRowReason.currency => l10n.configurationRowCurrency(part, name),
    TemplateRowReason.unlinked => l10n.configurationRowUnlinked(part, name),
    TemplateRowReason.unknown => l10n.configurationRowOther(part, name),
  };
}

/// What stands over the rows left out for [code].
String configurationReasonTitle(AppLocalizations l10n, ConfigurationRefusalCode code) => switch (code) {
  ConfigurationRefusalCode.clash => l10n.configurationLeftClash,
  ConfigurationRefusalCode.changedHere => l10n.configurationLeftChangedHere,
  ConfigurationRefusalCode.keptHere => l10n.configurationLeftKeptHere,
  ConfigurationRefusalCode.numberDate => l10n.configurationLeftNumberDate,
  ConfigurationRefusalCode.numberPair => l10n.configurationLeftNumberPair,
  ConfigurationRefusalCode.unknownHere => l10n.configurationLeftUnknownHere,
  ConfigurationRefusalCode.currency => l10n.configurationLeftCurrency,
  ConfigurationRefusalCode.price => l10n.configurationLeftPrice,
  ConfigurationRefusalCode.country || ConfigurationRefusalCode.vatRate => l10n.configurationLeftVatRate,
  ConfigurationRefusalCode.unlinked => l10n.configurationLeftUnlinked,
  ConfigurationRefusalCode.feature => l10n.configurationLeftFeature,
  ConfigurationRefusalCode.permission => l10n.configurationLeftPermission,
  ConfigurationRefusalCode.value => l10n.configurationLeftValue,
  ConfigurationRefusalCode.notCarried => l10n.configurationLeftNotCarried,
  ConfigurationRefusalCode.waits => l10n.configurationLeftWaits,
  ConfigurationRefusalCode.holidays => l10n.configurationLeftHolidays,
  ConfigurationRefusalCode.holidaysElsewhere => l10n.configurationLeftHolidaysElsewhere,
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
  ConfigurationRefusalCode.numberDate => Routes.settingsNumberSequences,
  ConfigurationRefusalCode.holidays || ConfigurationRefusalCode.holidaysElsewhere => Routes.openingDays,
  _ => null,
};

/// The rows of [refused] as they are named under their reason: "Services: Yoga, Pilates", a field in brackets where
/// only that field stayed out, and the part alone where the server names no row. Each with the page where it is
/// completed, or null.
List<({String text, String? route})> configurationLeftRows(AppLocalizations l10n, List<ConfigurationRefusal> refused) {
  final names = <String, Set<String>>{};
  for (final r in refused) {
    final rows = names.putIfAbsent(r.entity, () => {});
    if (r.entity == DeploymentEntity.identity.wire && r.field.isNotEmpty) {
      rows.add(configurationFieldName(l10n, ConfigurationField.fromWire(r.field)));
      continue;
    }
    if (r.name.isEmpty || r.entity == DeploymentEntity.setupAnswers.wire) continue;
    final name = _rowName(l10n, r.entity, r.name);
    final onlyField = r.code == ConfigurationRefusalCode.changedHere || r.code == ConfigurationRefusalCode.unlinked;
    rows.add(onlyField && r.field.isNotEmpty ? '$name (${configurationFieldName(l10n, ConfigurationField.fromWire(r.field))})' : name);
  }
  return [
    for (final MapEntry(key: entity, value: rows) in names.entries)
      (
        text: [deploymentEntityName(l10n, entity), if (rows.isNotEmpty) rows.join(', ')].join(': '),
        route: _completedAt(refused.first.code, entity),
      ),
  ];
}

/// Where a save was refused for a name, an address, a number or an account: in the words of the sheet for its own
/// fields, and with the part for a row.
String configurationNamesAPerson(AppLocalizations l10n, ConfigurationTextPlace where) {
  final part = where.part;
  if (part != null) {
    return l10n.configurationNamesAPerson(deploymentEntityName(l10n, part.wire), configurationFieldName(l10n, where.field));
  }
  return l10n.configurationNamesAPersonHere(switch (where.field) {
    ConfigurationField.name => l10n.librarySaveName,
    ConfigurationField.description => l10n.librarySaveDescription,
    final field => configurationFieldName(l10n, field),
  });
}
