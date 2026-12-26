// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2477 -- the platform owner's two sheets over the tax reference store:
// a form that creates a NEW version of a value (never edits one) and the
// history of a value. One typed form per domain; the server validates the
// shape again.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/vat/threshold_effects.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/tax_reference_commands.dart';
import '../../domain/einvoice_mandates.dart';
import 'tax_reference_code_fields.dart';
import 'tax_reference_component_fields.dart';
import 'tax_reference_gate_fields.dart';
import 'tax_reference_labels.dart';
import 'tax_reference_language_fields.dart';
import 'tax_reference_paper_fields.dart';
import 'tax_reference_postal_fields.dart';
import 'tax_reference_sales_fields.dart';
import 'tax_reference_threshold_fields.dart';
import 'tax_reference_withdrawal_fields.dart';
import 'vat_exemption_field.dart';

export 'tax_reference_labels.dart';

/// The state of one version form: its text fields and its three choices.
class _VersionForm {
  _VersionForm(this.domain, this.from, String today, this.format, [this.set])
      : fields = FormControllers({
          'country': from?.country ?? '',
          'key': from?.key ?? '',
          'valid_from': today,
          'source': from?.source ?? '',
          'label': switch (from?.value) {
            RateValue(:final label) => label,
            FormBoxValue(:final label) => label,
            AccountMapValue(:final label) => label,
            _ => '',
          },
          'role': switch (from?.value) {
            AccountMapValue(:final role) => role,
            _ => '',
          },
          'account': switch (from?.value) {
            AccountMapValue(:final account) => account,
            _ => '',
          },
          'state': from?.value is SalesTaxValue ? (from!.value as SalesTaxValue).state : '',
          'components': switch (from?.value) {
            SalesTaxValue v => salesTaxComponentsText(v),
            RateComponentValue v => rateComponentsText(v),
            _ => '',
          },
          ...taxReferenceExtraTexts(from?.value),
          ...documentLanguageTexts(from?.value), ...documentPaperTexts(from?.value), ...postalTexts(from?.value), ...withdrawalTexts(from?.value),
          'tax_code': switch (from?.value) {
            AccountMapValue(:final taxCode) => taxCode,
            _ => '',
          },
          ...formBoxTexts(from?.value),
          'percent': switch (from?.value) {
            RateValue(:final percent) => percentText(percent),
            RateComponentValue(:final percent) => percentText(percent),
            _ => '',
          },
          'reason': from?.value is RateValue ? (from!.value as RateValue).exemptionReason : '',
          'position': switch (from?.value) {
            RateValue(:final position) => '$position',
            GroupExampleValue(:final position) => '$position',
            CountryValue(:final position) => '$position',
            _ => '0',
          },
          'regime': from?.value is ExemptionTextValue ? (from!.value as ExemptionTextValue).regime : '',
          'text': from?.value is ExemptionTextValue ? (from!.value as ExemptionTextValue).text : '',
          'pattern': from?.value is VatIdPatternValue ? (from!.value as VatIdPatternValue).pattern : '',
          'years': from?.value is RetentionValue ? '${(from!.value as RetentionValue).years}' : '',
          ...thresholdTexts(from?.value, format), // #5227 -- amounts of the row's currency
          'currency': switch (from?.value) {
            ThresholdValue(:final currency) => currency,
            IssuingGateValue(:final currency) => currency,
            CountryValue(:final currency) => currency,
            _ => '',
          },
          'time_zone': from?.value is CountryValue ? (from!.value as CountryValue).timeZone : '',
          'from': switch (from?.value) {
            MandateValue(:final from) => from,
            _ => '',
          },
          'alias_of': from?.value is EuMemberValue ? (from!.value as EuMemberValue).aliasOf : '',
          'note': switch (from?.value) {
            CatalogueNoteValue(:final text) => text,
            GroupExampleValue(:final text) => text,
            _ => '',
          },
        }),
        group = switch (from?.value) {
          RateValue(:final group) => group,
          GroupExampleValue(:final group) => group,
          _ => VatGroup.standard.wire,
        },
        category = from?.value is RateValue ? (from!.value as RateValue).category : 'S',
        choice = taxReferenceChoicesOf(from?.value),
        flag = _flagsOf(from?.value),
        confirmed = from?.confirmed ?? false;

  final TaxDomain domain;
  final TaxReferenceRow? from;
  final AppFormat format;
  final TaxReferenceSet? set; // #5117 -- the stored values a new split must not compete with
  final FormControllers fields;
  String group;
  String category;
  bool confirmed;

  /// The closed-list choices (threshold effect, tax point rule, backstop,
  /// mandate duty) and the yes/no switches of the typed forms.
  final Map<String, String> choice;
  final Map<String, bool> flag;

  static Map<String, bool> _flagsOf(TaxValue? v) => {
        'invoice_option': v is TaxPointValue && v.invoiceOption,
        'cash_option': v is! TaxPointValue || v.cashOption,
        'supported': v is IssuingGateValue && v.supported,
        'requires_tax_number': v is IssuingGateValue && v.requiresTaxNumber,
        'national_channel_required':
            v is IssuingGateValue && v.nationalChannelRequired,
        'customer_language': v is DocumentLanguageValue && v.customerLanguage,
        datedClassSwitch: v is! WithdrawalPeriodValue || v.datedClassExcepted,
      };

  List<String> _groupList(String k) => [
        for (final g in fields.text(k).split(','))
          if (g.trim().isNotEmpty) g.trim(),
      ];

  /// Whether the lists of a return box name known groups, at least one, and
  /// none twice over (a group cannot be both taken and excluded).
  bool get groupListsValid {
    final known = VatGroup.values.map((g) => g.wire).toSet();
    final taken = _groupList('groups');
    final left = _groupList('exclude_groups');
    return (taken.isNotEmpty || left.isNotEmpty) &&
        [...taken, ...left].every(known.contains) &&
        !taken.any(left.contains);
  }

  double? get percent => parseRateInput(fields.text('percent'));

  /// The small values: a duty and a retention clock (both begin on a day),
  /// and a country of the creation catalogue.
  TaxValue _pairedValue() => switch (domain) {
        TaxDomain.mandate => MandateValue(duty: choice['duty']!, from: fields.text('from')),
        TaxDomain.country => countryValueOf(fields, choice),
        TaxDomain.documentLanguage => documentLanguageValueOf(fields, flag),
        TaxDomain.documentPaper => documentPaperValueOf(fields, choice),
        TaxDomain.postalCountry || TaxDomain.subdivision => postalValueOf(domain, fields), // #4536
        TaxDomain.withdrawalPeriod => withdrawalValueOf(fields, flag),
        _ => RetentionValue(years: int.tryParse(fields.text('years')) ?? 0, from: choice['start']!),
      };

  TaxValue value() => switch (domain) {
        TaxDomain.rate => RateValue(
            label: fields.text('label'),
            percent: percent ?? 0,
            group: group,
            category: category,
            exemptionReason: fields.text('reason'),
            position: int.tryParse(fields.text('position')) ?? 0,
          ),
        TaxDomain.threshold => thresholdValueOf(fields, choice['effect']!, format),
        TaxDomain.taxPoint => TaxPointValue(
            standard: choice['standard']!,
            invoiceOption: flag['invoice_option']!,
            cashOption: flag['cash_option']!,
            cashBackstop: choice['cash_backstop']!,
            // the form has no field for it, so a new version keeps what the row says about goods
            goods: switch (from?.value) {
              TaxPointValue(:final goods) => goods,
              _ => '',
            },
          ),
        TaxDomain.mandate || TaxDomain.retention || TaxDomain.country || TaxDomain.documentLanguage || TaxDomain.documentPaper ||
            TaxDomain.postalCountry || TaxDomain.subdivision || TaxDomain.withdrawalPeriod => _pairedValue(),
        TaxDomain.issuingGate => IssuingGateValue(
            supported: flag['supported']!,
            requiresTaxNumber: flag['requires_tax_number']!,
            nationalChannelRequired: flag['national_channel_required']!,
            currency: fields.text('currency').toUpperCase(),
            taxSystem: choice['tax_system']!,
            outsideVatPostalCodes: postalPrefixesOf(fields.text('outside_vat_postal_codes')),
          ),
        TaxDomain.salesTax => SalesTaxValue(
            state: fields.text('state').toUpperCase(),
            components: parseSalesTaxComponents(fields.text('components')) ?? const [],
          ),
        TaxDomain.taxability => TaxabilityValue(status: choice['status']!),
        TaxDomain.rateComponent => RateComponentValue(
            percent: percent ?? 0,
            components: parseRateComponents(fields.text('components')) ?? const [],
          ),
        TaxDomain.formBox => FormBoxValue(
            label: fields.text('label'),
            groups: _groupList('groups'),
            excludeGroups: _groupList('exclude_groups'),
            categories: _groupList('categories'),
          ),
        TaxDomain.accountMap => AccountMapValue(
            format: choice['format']!,
            role: fields.text('role'),
            account: fields.text('account'),
            taxCode: fields.text('tax_code'),
            label: fields.text('label'),
          ),
        TaxDomain.euMember => EuMemberValue(aliasOf: fields.text('alias_of')),
        TaxDomain.mention => ExemptionTextValue(
            regime: fields.text('regime'), text: fields.text('text')),
        TaxDomain.vatIdPattern => VatIdPatternValue(pattern: fields.text('pattern')),
        TaxDomain.catalogueNote => CatalogueNoteValue(text: fields.text('note')),
        TaxDomain.groupExample => GroupExampleValue(
            group: group,
            text: fields.text('note'),
            position: int.tryParse(fields.text('position')) ?? 0,
          ),
      };

  TaxVersionDraft draft() => TaxVersionDraft(
        domain: domain,
        country: fields.text('country'),
        key: fields.text('key'),
        value: value(),
        source: fields.text('source'),
        confirmed: confirmed,
        validFrom: fields.text('valid_from'),
      );

  FieldErrors errors(AppLocalizations l10n, TaxReferenceCommands commands) {
    final problems = commands.validate(
      country: fields.text('country'),
      key: fields.text('key'),
      validFrom: fields.text('valid_from'),
      source: fields.text('source'),
    );
    String? need(String k) => fields.text(k).isEmpty ? l10n.taxRefRequired : null;
    return {
      if (problems.contains(TaxVersionProblem.country)) 'country': l10n.taxRefCountry,
      if (problems.contains(TaxVersionProblem.key)) 'key': l10n.taxRefRequired,
      if (problems.contains(TaxVersionProblem.date)) 'valid_from': l10n.taxRefInvalidDate,
      if (problems.contains(TaxVersionProblem.source)) 'source': l10n.taxRefRequired,
      ..._keyedErrors(l10n),
      if (domain == TaxDomain.mention) ...{
        'regime': ?need('regime'),
        'text': ?need('text'),
      },
      if (domain == TaxDomain.vatIdPattern) 'pattern': ?need('pattern'),
      if (domain == TaxDomain.catalogueNote || domain == TaxDomain.groupExample)
        'note': ?need('note'),
      if (domain == TaxDomain.threshold) ...thresholdFieldErrors(l10n, fields, format),
      if (domain == TaxDomain.retention && (int.tryParse(fields.text('years')) ?? 0) < 1)
        'years': l10n.taxRefInvalidNumber,
      if (domain == TaxDomain.country) ...countryFieldErrors(l10n, fields),
      if (domain == TaxDomain.documentLanguage) ...documentLanguageFieldErrors(l10n, fields),
      if (domain == TaxDomain.documentPaper) ...documentPaperFieldErrors(l10n, fields, choice),
      ...postalFieldErrors(l10n, domain, fields), // #4536
      if (domain == TaxDomain.withdrawalPeriod) ...withdrawalFieldErrors(l10n, fields),
      if (domain == TaxDomain.mandate &&
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fields.text('from')))
        'from': l10n.taxRefInvalidDate,
    };
  }

  /// The refusals of the domains whose value carries a label or a key of its
  /// own (rates, return boxes, export accounts).
  FieldErrors _keyedErrors(AppLocalizations l10n) {
    String? need(String k) => fields.text(k).isEmpty ? l10n.taxRefRequired : null;
    final p = percent;
    return {
      if (domain == TaxDomain.rate) ...{
        'label': ?need('label'),
        if (p == null || p < 0 || p > 99.999) 'percent': l10n.taxRefInvalidNumber,
      },
      if (domain == TaxDomain.formBox) ...{
        'label': ?need('label'),
        if (!groupListsValid) 'groups': l10n.taxRefInvalidGroups,
      },
      if (domain == TaxDomain.salesTax) ...{
        if (!RegExp(r'^[A-Za-z]{2}$').hasMatch(fields.text('state')))
          'state': l10n.taxRefInvalidState,
        if (parseSalesTaxComponents(fields.text('components')) == null)
          'components': l10n.taxRefInvalidComponents,
      },
      if (domain == TaxDomain.rateComponent) ...{
        if (p == null || p <= 0 || p > 99.999) 'percent': l10n.taxRefInvalidNumber,
        if (!rateComponentsAddUp(parseRateComponents(fields.text('components')), p))
          'components': l10n.taxRefInvalidRateComponents
        else if (rateComponentConflictIn(set, fields, p!) case final other?)
          'components': l10n.taxRefRateComponentConflict(other),
      },
      if (domain == TaxDomain.accountMap) ...{
        'role': ?need('role'),
        if (fields.text('account').isEmpty && fields.text('tax_code').isEmpty)
          'account': l10n.taxRefInvalidAccount,
      },
    };
  }

  // #4501 -- a country, a currency or a time zone is picked, any other field is text (tax_reference_code_fields.dart)
  Widget _codeOrText(String k, String label, {bool enabled = true, TextInputType? type}) =>
      taxReferenceField(fields[k], k, label, enabled: enabled, type: type);

  Widget _choice(String k, String label, String current, Iterable<String> items,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: AppDropdownField<String>(
          key: ValueKey('tax-ref-$k'),
          label: label,
          value: current,
          items: [for (final i in items) (i, i)],
          onChanged: (x) => onChanged(x ?? current),
        ),
      );

  Widget _switch(String k, String label, VoidCallback refresh) => SwitchListTile(
        key: ValueKey('tax-ref-$k'),
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: flag[k]!,
        onChanged: (x) {
          flag[k] = x;
          refresh();
        },
      );

  Widget _pick(String k, String label, Iterable<String> items) => _choice(k, label, choice[k]!, items, (x) => choice[k] = x);
  Widget _exemption(String k, String label) => taxReferenceExemptionField(fields[k], category, label); // #4501

  List<Widget> _domainFields(AppLocalizations l10n, VoidCallback refresh) =>
      switch (domain) {
        TaxDomain.threshold => [
            _codeOrText('currency', l10n.taxRefCurrency),
            thresholdAmountField(fields, 'cents', l10n.taxRefCents, format, isRequired: true),
            _pick('effect', l10n.taxRefEffect, thresholdEffects),
            thresholdAmountField(fields, 'charge_cents', l10n.taxRefChargeCents, format, isRequired: false),
          ],
        TaxDomain.taxPoint => [
            _pick('standard', l10n.taxRefStandardRule,
                const ['invoice', 'receipt', 'service_period', 'earlier_of']),
            _switch('invoice_option', l10n.taxRefInvoiceOption, refresh),
            _switch('cash_option', l10n.taxRefCashOption, refresh),
            _pick('cash_backstop', l10n.taxRefCashBackstop,
                const ['none', 'end_of_following_year', 'one_year_after_issue']),
          ],
        TaxDomain.retention => [
            _codeOrText('years', l10n.taxRefYears, type: TextInputType.number),
            _pick('start', l10n.taxRefRetentionStart, const ['fiscal_year_end', 'document_date']),
          ],
        TaxDomain.mandate => [
            _pick('duty', l10n.taxRefDuty, MandateDuty.values.map((d) => d.wire)),
            _codeOrText('from', l10n.taxRefFrom),
          ],
        TaxDomain.issuingGate => [
            _switch('supported', l10n.taxRefSupported, refresh),
            _switch('requires_tax_number', l10n.taxRefRequiresTaxNumber, refresh),
            _switch('national_channel_required', l10n.taxRefNationalChannel, refresh),
            _codeOrText('currency', l10n.taxRefCurrency),
            _pick('tax_system', l10n.taxRefTaxSystem, const ['vat', salesTaxSystem]),
            _codeOrText('outside_vat_postal_codes', l10n.taxRefOutsideVatPostalCodes),
          ],
        TaxDomain.salesTax => [
            _codeOrText('state', l10n.taxRefState),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: salesTaxComponentsField(fields, l10n),
            ),
          ],
        TaxDomain.taxability => [
            _pick('status', l10n.taxRefStatus, taxabilityStatuses),
          ],
        TaxDomain.country => [
            _codeOrText('currency', l10n.taxRefCurrency), _codeOrText('time_zone', l10n.taxRefTimeZone),
            _pick('banking_scheme', l10n.taxRefBankingScheme, bankingSchemeNames),
            _codeOrText('position', l10n.taxRefPosition, type: TextInputType.number),
            _codeOrText('wallets', l10n.taxRefWallets), // #4648
          ],
        TaxDomain.documentPaper => [_pick('paper', l10n.taxRefPaper, paperWires), _codeOrText('papers', l10n.taxRefPapers)],
        TaxDomain.postalCountry || TaxDomain.subdivision => [for (final f in postalFieldsOf(l10n, domain)) _codeOrText(f.key, f.label)],
        TaxDomain.withdrawalPeriod => [for (final f in withdrawalFieldsOf(l10n)) _codeOrText(f.key, f.label),
            _switch(datedClassSwitch, l10n.taxRefDatedClassExcepted, refresh)],
        TaxDomain.documentLanguage => [_codeOrText('languages', l10n.taxRefLanguages),
            _switch('customer_language', l10n.taxRefCustomerLanguage, refresh), _codeOrText('required_languages', l10n.taxRefRequiredLanguages)],
        TaxDomain.rateComponent => [
            _codeOrText('percent', l10n.taxRefPercent, type: TextInputType.number),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: rateComponentsField(fields, l10n),
            ),
          ],
        TaxDomain.rate => [
            _codeOrText('label', l10n.taxRefLabel),
            _codeOrText('percent', l10n.taxRefPercent, type: TextInputType.number),
            _choice('group', l10n.taxRefGroup, group,
                VatGroup.values.map((g) => g.wire), (x) => group = x),
            _choice('category', l10n.taxRefCategory, category,
                const ['S', 'Z', 'E', 'O'], (x) { category = x; refresh(); }),
            _exemption('reason', l10n.taxRefExemptionReason),
            _codeOrText('position', l10n.taxRefPosition, type: TextInputType.number),
          ],
        TaxDomain.formBox => [
            _codeOrText('label', l10n.taxRefLabel),
            _codeOrText('groups', l10n.taxRefGroups),
            _codeOrText('exclude_groups', l10n.taxRefExcludeGroups),
            _codeOrText('categories', l10n.taxRefCategories),
          ],
        TaxDomain.accountMap => [
            _pick('format', l10n.taxRefFormat,
                const ['coa', 'fec', 'datev', 'sage', 'saf_t', 'ch_kmu']),
            _codeOrText('role', l10n.taxRefRole), Text([l10n.taxRefSafTKeys, l10n.taxRefChKmuKeys].join('\n')), // #2379 #2377
            _codeOrText('account', l10n.taxRefAccount),
            _codeOrText('tax_code', l10n.taxRefTaxCode),
            _codeOrText('label', l10n.taxRefLabel),
          ],
        TaxDomain.euMember => [
            Text(l10n.taxRefMemberEmpty),
            _codeOrText('alias_of', l10n.taxRefAliasOf),
          ],
        TaxDomain.mention => [
            _codeOrText('regime', l10n.taxRefRegime),
            _codeOrText('text', l10n.taxRefText),
          ],
        TaxDomain.vatIdPattern => [_codeOrText('pattern', l10n.taxRefPattern)],
        TaxDomain.catalogueNote => [_codeOrText('note', l10n.taxRefText)],
        TaxDomain.groupExample => [
            _choice('group', l10n.taxRefGroup, group,
                VatGroup.values.map((g) => g.wire), (x) => group = x),
            _codeOrText('note', l10n.taxRefText),
            _codeOrText('position', l10n.taxRefPosition, type: TextInputType.number),
          ],
      };

  List<Widget> build(AppLocalizations l10n, VoidCallback refresh) => [
        _codeOrText('country', l10n.taxRefCountry, enabled: from == null),
        _codeOrText('key', l10n.repartitionWeight, enabled: from == null),
        ..._domainFields(l10n, refresh),
        _codeOrText('valid_from', l10n.taxRefValidFrom),
        _codeOrText('source', l10n.taxRefSource),
        SwitchListTile(
          key: const ValueKey('tax-ref-confirmed'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.taxRefConfirmed),
          value: confirmed,
          onChanged: (x) {
            confirmed = x;
            refresh();
          },
        ),
      ];
}

/// Opens the form. [from] is the version being superseded (its fields
/// prefill and its country and key are fixed); without it a new value of
/// [domain] is added. Returns whether a version was saved.
Future<bool> showTaxReferenceVersionSheet(
  BuildContext context, {
  required TaxReferenceCommands commands,
  required String today,
  required TaxDomain domain,
  TaxReferenceRow? from,
  TaxReferenceSet? set,
}) {
  final l10n = context.l10n;
  final form = _VersionForm(domain, from, today, appFormatOf(context), set);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: '${l10n.taxRefNewVersion} · ${taxDomainLabel(context, domain)}',
      submitLabel: l10n.taxRefSave,
      submitKey: const ValueKey('tax-reference-save'),
      onDispose: form.fields.dispose,
      validate: () => form.errors(l10n, commands),
      onSubmit: () async {
        try {
          await commands.saveVersion(form.draft());
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.error('money', 'tax reference save failed',
              error: e, stackTrace: st);
          return rateComponentRefusalText(l10n, e) ?? l10n.taxRefCouldNotSave;
        }
      },
      builder: (context, refresh) => form.build(l10n, refresh),
    ),
  );
}
