// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for one value of a configuration: its part, its row by its name and its field, in the words the settings
// and the forms use for the same things. Read by the page of one configuration and by the comparison.
import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../domain/configuration_field.dart';
import '../domain/configuration_path.dart';
import '../domain/deployment.dart';
import '../domain/workspace_feature.dart';
import 'configuration_words.dart';
import 'feature_names.dart';
import 'settings_labels.dart';
import 'widgets/deployment_preview_task.dart';
import 'widgets/local_setup_views.dart';

/// Where a value stands, in words: [row] is empty for a value of the business itself.
typedef ConfigurationPathWords = ({String part, String row, String field});

/// The fields the settings and the forms have a word for and the exported tables have none.
final _wordOf = <String, String Function(AppLocalizations)>{
  'accessories': (l) => l.accessoriesTitle,
  'allow_past_bookings': (l) => l.policyAllowPastTitle,
  'amount_minor': (l) => l.exportColumnNameAmount,
  'base_fee_cents': (l) => l.planBaseFeeLabel,
  'between_days': (l) => l.dunningBetweenDays,
  'category': (l) => l.servicesCategory,
  'company_id': (l) => l.exportColumnNameCompany,
  'count_every_days': (l) => l.itemGroupCountEvery,
  'country': (l) => l.workspaceCountryLabel,
  'country_code': (l) => l.workspaceCountryLabel,
  'currency_code': (l) => l.exportColumnNameCurrency,
  'day': (l) => l.calendarDay,
  'default_locale': (l) => l.languageTitle,
  'default_purchase_unit': (l) => l.itemGroupPurchaseUnit,
  'default_receive_unit': (l) => l.itemGroupReceiveUnit,
  'discount_days': (l) => l.paymentTermProfileDiscountDays,
  'discount_percent': (l) => l.paymentTermProfileDiscountPercent,
  'due_days': (l) => l.paymentTermProfileDueDays,
  'end_of_month': (l) => l.paymentTermProfileEndOfMonth,
  'first_after_days': (l) => l.dunningFirstAfterDays,
  'from_unit': (l) => l.scheduleUnitLabel,
  'generate_weeks_ahead': (l) => l.sessionTimetableWeeksLabel,
  'granularity': (l) => l.workspaceConfigGranularity,
  'group': (l) => l.stockExpiryGroup,
  'h': (l) => l.exportColumnNameHeight,
  'included_half_days': (l) => l.planIncludedLabel,
  'late_penalty_rate': (l) => l.paymentTermProfileLatePenalty,
  'max_duration_minutes': (l) => l.policyMaxDurationTitle,
  'min_age': (l) => l.itemGroupMinAge,
  'min_duration_minutes': (l) => l.policyMinDurationTitle,
  'min_role': (l) => l.documentsRoleLabel,
  'names': (l) => l.exportColumnNameName,
  'open_weekdays': (l) => l.availabilityOpenWeekdays,
  'overage_fee_cents': (l) => l.planOverageLabel,
  'parent': (l) => l.itemGroupParent,
  'percent': (l) => l.exportColumnNameVatPercent,
  'place': (l) => l.calendarFilterPlace,
  'purchase_vat_rate': (l) => l.itemGroupPurchaseVat,
  'recovery_indemnity_minor': (l) => l.paymentTermsFieldRecovery,
  'required': (l) => l.projectsRequired,
  'simultaneous_reservations': (l) => l.memberSimultaneousLimitLabel,
  'site': (l) => l.stockPlaceKindSite,
  'street': (l) => l.siteStreet,
  'supplement_cents': (l) => l.accessoriesSupplement,
  'to_unit': (l) => l.scheduleUnitLabel,
  'unit': (l) => l.scheduleUnitLabel,
  'url': (l) => l.directoryLinkAction,
  'valid_from': (l) => l.taxRefValidFrom,
  'valid_to': (l) => l.quoteFieldValidUntil,
  'validity_days': (l) => l.sessionProductValidity,
  'validity_months': (l) => l.carnetValidity,
  'vat_mode': (l) => l.chargeCodeVat,
  'w': (l) => l.exportColumnNameWidth,
  'work_end_minutes': (l) => l.availabilityWorkEnd,
  'work_start_minutes': (l) => l.availabilityWorkStart,
};

/// What the field [name] is called; one without a word of its own is "another detail".
String configurationColumnName(AppLocalizations l10n, String name) {
  final field = ConfigurationField.fromWire(name);
  if (field != ConfigurationField.unknown) return configurationFieldName(l10n, field);
  if (_wordOf[name] case final word?) return word(l10n);
  final column = l10n.exportColumnName(name);
  return column == name ? l10n.configurationFieldOther : column;
}

/// The words for the value at [path].
ConfigurationPathWords configurationPathWords(AppLocalizations l10n, ConfigurationPath path) {
  if (path.wording) return (part: l10n.wordingTitle, row: '', field: l10n.configurationFieldOther);
  final row = path.rows.join(' · ');
  final part = path.part == DeploymentEntity.unknown
      ? l10n.configurationFieldOther
      : deploymentEntityName(l10n, path.part.wire);
  return switch (path.part) {
    // a function is told by its own name
    DeploymentEntity.features => (
      part: part,
      row: '',
      field: switch (WorkspaceFeature.values.where((f) => f.dbKey == path.field).firstOrNull) {
        final feature? => featureName(l10n, feature),
        null => l10n.configurationFieldOther,
      },
    ),
    // a setting is one value: its name says it all
    DeploymentEntity.businessSettings when row.isNotEmpty => (
      part: part,
      row: '',
      field: switch (settingLabel(l10n, row)) {
        final label when label != row => label,
        _ => l10n.configurationFieldOther,
      },
    ),
    DeploymentEntity.validationRules when row.isNotEmpty => (
      part: part,
      row: eventTypeWord(l10n, row),
      field: configurationColumnName(l10n, path.field),
    ),
    _ => (part: part, row: row, field: configurationColumnName(l10n, path.field)),
  };
}
