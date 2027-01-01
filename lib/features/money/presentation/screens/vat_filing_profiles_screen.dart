// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- Master data › VAT filing profiles: who files the VAT returns of the business in a country, with the day each set of facts
// applies from (the tax office, the country's tax number, the period, the Italian declarant, the Spanish flags). A row is never changed:
// opening one starts a new row from its facts and a day of its own; a row is retired and brought back. A return keeps the row it was
// prepared under.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/jurisdiction/installed_vat_filings.dart';
import '../../application/vat_filing_profile_commands.dart';
import '../../domain/vat_filing_profile.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/vat_filing_profile_providers.dart';

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, VatFilingProfileProblem problem) => switch (problem) {
  VatFilingProfileProblem.malformed => l10n.vatFilingProfileMalformed,
  VatFilingProfileProblem.facts => l10n.vatFilingProfileFactsInvalid,
  VatFilingProfileProblem.taken => l10n.vatFilingProfileTaken,
  VatFilingProfileProblem.failed => l10n.vatFilingProfileSaveFailed,
};

class VatFilingProfilesScreen extends ConsumerWidget {
  const VatFilingProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: a row per country and day in a table, the worded "Add" in the bar
    return MasterListPage(
      title: l10n.featureVatFilingProfilesTitle,
      intro: l10n.vatFilingProfilesSubtitle,
      create: ListNew(
        key: const ValueKey('vat-filer-add'),
        label: l10n.vatFilingProfileAdd,
        onPressed: workspace == null
            ? null
            : () => _Editor.open(context, ref, workspace.id, workspace.countryCode, null),
      ),
      actions: [HelpDot(l10n.featureVatFilingProfilesTitle, anchor: MoneyHelpAnchor.moneyVatFilingProfiles)],
      table: workspace == null
          ? const LoadingView()
          : _Filers(workspaceId: workspace.id, businessCountry: workspace.countryCode),
    );
  }
}

const _fOffice = 'office';
const _fOfficeCode = 'officeCode';
const _fTaxNumber = 'taxNumber';
const _fFiscalCode = 'fiscalCode';

/// The country a new row starts with: the business's own when its filing is installed, else the first installed filing's.
String _defaultFilingCountry(String businessCountry) =>
    businessCountry.isNotEmpty && isKnownOrEmptyCountry(businessCountry, list: CountryList.filing)
    ? businessCountry
    : installedVatFilings.first.descriptor.country;

/// What the sheet of a new row holds while it is open: from [from]'s facts when given, from [today].
class _Draft {
  /// A draft from [from]'s facts and [fromCountry] (a row opened from another), or a new one for [businessCountry].
  _Draft({required String businessCountry, required DateTime today, VatFilerProfile? from, String? fromCountry})
    // a stored country is kept as stored, even one whose filing is no longer installed: the lookup shows it with its
    // error and it is saved unchanged unless another is picked
    : country = TextEditingController(text: fromCountry ?? _defaultFilingCountry(businessCountry)),
      validFrom = today,
      period = from?.period ?? '',
      role = from?.text(VatFilingFactKeys.declarantRole) ?? '',
      redeme = from?.flag(VatFilingFactKeys.monthlyRefund) ?? false,
      sii = from?.flag(VatFilingFactKeys.immediateSupply) ?? false,
      cash = from?.flag(VatFilingFactKeys.cashCriterionRecipient) ?? false,
      fields = FormControllers({
        _fOffice: from?.taxOffice ?? '',
        _fOfficeCode: from?.taxOfficeCode ?? '',
        _fTaxNumber: from?.taxNumber ?? '',
        _fFiscalCode: from?.text(VatFilingFactKeys.declarantFiscalCode) ?? '',
      });

  /// The country lookup's text: the ISO code of the country whose returns the row files.
  final TextEditingController country;
  DateTime validFrom;
  String period;
  String role;
  bool redeme;
  bool sii;
  bool cash;
  final FormControllers fields;

  /// The code the lookup holds, as the server stores it.
  String get countryCode => country.text.trim().toUpperCase();

  /// What the country's file asks beyond the tax office and the period.
  Set<String> get asked => vatFilingOf(countryCode)?.factsAsked ?? const <String>{};

  /// Releases the country lookup's and the fields' controllers when the sheet closes.
  void dispose() {
    country.dispose();
    fields.dispose();
  }

  VatFilerProfile read() {
    final asked = this.asked;
    return VatFilerProfile(
      validFrom: DateTime(validFrom.year, validFrom.month, validFrom.day),
      taxOffice: fields.text(_fOffice).trim(),
      taxOfficeCode: fields.text(_fOfficeCode).trim(),
      taxNumber: asked.contains('taxNumber') ? fields.text(_fTaxNumber).trim() : '',
      period: period,
      facts: {
        if (asked.contains('italianDeclarant')) ...{
          VatFilingFactKeys.declarantFiscalCode: fields.text(_fFiscalCode).trim().toUpperCase(),
          VatFilingFactKeys.declarantRole: role,
        },
        if (asked.contains('spanishFacts')) ...{
          VatFilingFactKeys.monthlyRefund: redeme,
          VatFilingFactKeys.immediateSupply: sii,
          VatFilingFactKeys.cashCriterionRecipient: cash,
        },
      },
    );
  }
}

/// A switch of the sheet: [set] stores the answer, the sheet draws again.
Widget _switch(String key, String title, {required bool value, required ValueChanged<bool> set, required VoidCallback refresh}) => AppSwitchRow(
  key: ValueKey(key),
  title: title,
  value: value,
  onChanged: (v) {
    set(v);
    refresh();
  },
);

/// The fields of the sheet for [d]'s country: the tax office and the period always, the country's own facts beside them.
List<Widget> _draftFields(_Draft d, AppLocalizations l10n, VoidCallback refresh) {
  final asked = d.asked;
  final roles = vatFilingOf(d.countryCode)?.factChoices['declarantRole'] ?? const <String>[];
  return [
    // only the installed filings are offered; a pick redraws the sheet, whose fields follow the country's file
    CountryField(
      key: const ValueKey('vat-filer-country'),
      controller: d.country,
      list: CountryList.filing,
      onPicked: (_) => refresh(),
    ),
    AppDateField(
      key: const ValueKey('vat-filer-from'),
      label: l10n.taxRefValidFrom,
      value: d.validFrom,
      onChanged: (r) {
        d.validFrom = r.date ?? d.validFrom;
        refresh();
      },
    ),
    AppTextField(key: const ValueKey('vat-filer-office'), controller: d.fields[_fOffice], label: l10n.vatFilingProfileTaxOffice),
    const FormGap(),
    AppTextField(key: const ValueKey('vat-filer-office-code'), controller: d.fields[_fOfficeCode], label: l10n.vatFilingProfileTaxOfficeCode),
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('vat-filer-period'),
      label: l10n.vatDeclPeriodField,
      value: d.period,
      items: [
        ('', l10n.vatFilingProfilePeriodBusiness),
        ('month', l10n.vatDeclPeriodMonth),
        ('quarter', l10n.vatDeclPeriodQuarter),
        ('annual', l10n.vatDeclPeriodAnnual),
      ],
      onChanged: (v) {
        d.period = v ?? '';
        refresh();
      },
    ),
    if (asked.contains('taxNumber'))
      AppTextField(key: const ValueKey('vat-filer-tax-number'), controller: d.fields[_fTaxNumber], label: l10n.vatDeclFilingTaxNumberField),
    if (asked.contains('italianDeclarant')) ...[
      AppTextField(key: const ValueKey('vat-filer-it-cf'), controller: d.fields[_fFiscalCode], label: l10n.vatDeclFilingItDeclarantCf),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('vat-filer-it-role'),
        label: l10n.vatDeclFilingItDeclarantRole,
        value: roles.contains(d.role) ? d.role : null,
        items: [for (final r in roles) (r, r)],
        onChanged: (v) {
          d.role = v ?? '';
          refresh();
        },
      ),
    ],
    if (asked.contains('spanishFacts')) ...[
      _switch('vat-filer-es-redeme', l10n.vatDeclFilingEsMonthlyRefund, value: d.redeme, set: (v) => d.redeme = v, refresh: refresh),
      _switch('vat-filer-es-sii', l10n.vatDeclFilingEsSii, value: d.sii, set: (v) => d.sii = v, refresh: refresh),
      _switch('vat-filer-es-cash', l10n.vatDeclFilingEsCashRecipient, value: d.cash, set: (v) => d.cash = v, refresh: refresh),
    ],
  ];
}

/// What the page does: the sheet of a new row, and what the server refused of a change.
abstract final class _Editor {
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, VatFilingProfileProblem? problem) async {
    ref.invalidate(vatFilingProfilesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  /// A new row: from [from]'s facts when given (a row is never changed), from today.
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, String businessCountry, VatFilingProfile? from) async {
    final l10n = context.l10n;
    final commands = ref.read(vatFilingProfileCommandsProvider);
    final draft = _Draft(businessCountry: businessCountry, today: ref.read(clockProvider).now(), from: from?.facts, fromCountry: from?.countryCode);
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.vatFilingProfileNewTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('vat-filer-save'),
        onDispose: draft.dispose,
        onSubmit: () async {
          final problem = await commands.save(workspaceId, countryCode: draft.countryCode, facts: draft.read());
          ref.invalidate(vatFilingProfilesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => _draftFields(draft, l10n, refresh),
      ),
    );
  }
}

/// The rows as a records table: the country, the day the facts apply from, the tax office and whether retired; the
/// newest day first within a country. A row opens a new row from its facts.
class _Filers extends ConsumerWidget {
  const _Filers({required this.workspaceId, required this.businessCountry});

  final String workspaceId;
  final String businessCountry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(vatFilingProfileCommandsProvider);
    final read = ref.watch(vatFilingProfilesProvider(workspaceId));
    // the newest day first within a country, the retired after those in use
    final rows = [...read.recordRows]
      ..sort((a, b) => a.retired != b.retired
          ? (a.retired ? 1 : -1)
          : a.countryCode == b.countryCode
          ? b.facts.validFrom.compareTo(a.facts.validFrom)
          : a.countryCode.compareTo(b.countryCode));
    Future<void> retire(VatFilingProfile p, {required bool retired}) async {
      final problem = await commands.setRetired(workspaceId, p.id, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    String office(VatFilingProfile p) => p.facts.taxOffice.isEmpty ? l10n.vatFilingProfileNoOffice : p.facts.taxOffice;
    List<RecordAction<VatFilingProfile>> actions(VatFilingProfile p) => retireActions(l10n, retired: p.retired, run: retire);
    return RecordsTable<VatFilingProfile>(
      tableId: 'vat-filers',
      rows: rows,
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(vatFilingProfilesProvider(workspaceId)),
      keyOf: (p) => p.id,
      nameOf: (p) => '${p.countryCode} ${office(p)}',
      searchText: (p) => '${p.countryCode} ${office(p)}',
      onOpen: (p) {
        if (!p.retired) unawaited(_Editor.open(context, ref, workspaceId, businessCountry, p));
      },
      empty: Center(child: Text(l10n.vatFilingProfilesEmpty, key: const ValueKey('vat-filers-none'))),
      chips: retiredChips(l10n, (p) => p.retired),
      columns: [
        RecordColumn(
          id: 'country',
          label: l10n.workspaceCountryLabel,
          hideable: false,
          sortKey: (p) => p.countryCode,
          cell: (_, p) => Text(p.countryCode, key: ValueKey('vat-filer-open-${p.id}')),
        ),
        RecordColumn(
          id: 'from',
          label: l10n.taxRefValidFrom,
          kind: RecordColumnKind.date,
          rank: 1,
          flex: 2,
          sortKey: (p) => p.facts.validFrom,
          cell: (_, p) => Text(format.date(p.facts.validFrom)),
        ),
        RecordColumn(
          id: 'office',
          label: l10n.vatFilingProfileTaxOffice,
          rank: 2,
          flex: 3,
          sortKey: office,
          cell: (_, p) => Text(office(p), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          kind: RecordColumnKind.state,
          rank: 0,
          staysBeside: false,
          cell: (_, p) => Text(p.retired ? l10n.expenseCategoryRetiredMark : ''),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, p) => RecordCard<VatFilingProfile>(
        key: ValueKey('vat-filer-open-${p.id}'),
        row: p,
        title: l10n.vatFilingProfileSummary(p.countryCode, format.date(p.facts.validFrom)),
        subtitle: p.retired ? l10n.expenseCategoryRetiredMark : office(p),
        actions: actions(p),
        keyOf: (a) => ValueKey('vat-filer-${a.id}-${p.id}'),
      ),
    );
  }
}
