// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4005 — Settings › Organisation › Add a house abroad: the head's owner
// makes a business of its own in another country or currency, carrying the
// head's configuration. The country comes first; the currency, the time zone
// and the documents' language are proposed from it and stay editable. Before
// the button the form says what travels, what arrives to be priced and what
// does not travel: the person knows before a legal entity's business exists.
// One opened form is one request: a retry answers the same house.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/country/country_catalog.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/time_zone_picker.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/master_data_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/start_workspace.dart' show isKnownCurrency;
import '../../domain/organisation.dart';
import '../../providers/country_choice_notice.dart';
import '../../providers/organisation_providers.dart';
import 'organisation_sheet.dart' show organisationRefusalText;

/// The languages a house's documents may speak: the app's own.
List<String> get _houseLanguages => [
  for (final l in AppLocalizations.supportedLocales) l.languageCode,
];

/// The documents' language proposed for [country]: the language the
/// country's first format locale pairs with it, when the documents speak it;
/// English otherwise.
@visibleForTesting
String proposedHouseLanguage(String country) {
  final paired = kFormatLocales
      .where((l) => l.endsWith('_${country.toUpperCase()}'))
      .map((l) => l.split('_').first)
      .firstOrNull;
  return paired != null && _houseLanguages.contains(paired) ? paired : 'en';
}

/// The values a change of country from [from] to [to] leaves: each one the
/// person has not changed follows the new country; one they chose stays.
@visibleForTesting
({String currency, String timezone, String language}) houseProposalAfter(
  Country from,
  Country to, {
  required String currency,
  required String timezone,
  required String language,
}) => (
  currency: currency.trim() == from.currencyCode ? to.currencyCode : currency,
  timezone: timezone == from.defaultTimezone ? to.defaultTimezone : timezone,
  language: language == proposedHouseLanguage(from.code)
      ? proposedHouseLanguage(to.code)
      : language,
);

/// What the house form refuses, by field: no name, or a text a lookup holds
/// that names no country, currency or language, which is refused rather than
/// sent. The house is made in [country], the one last picked; the sheet lets
/// the lookups take what was typed before this runs.
FieldErrors _houseFieldErrors(
  AppLocalizations l10n,
  FormControllers fields,
  Country country,
) => {
  if (fields.text('name').isEmpty) 'name': l10n.organisationRefusedNoName,
  if (fields.text('country') != country.code)
    'country': l10n.masterDataUnlisted,
  if (!isKnownCurrency(fields.text('currency')))
    'currency': l10n.masterDataUnlisted,
  if (!_houseLanguages.contains(fields.text('language')))
    'language': l10n.masterDataUnlisted,
};

/// Opens the form for a house of [organisation]; the new house's id once it
/// exists, null when the person leaves the form.
abstract final class AddHouseForm {
  static Future<String?> open(
    BuildContext context,
    WidgetRef ref,
    Organisation organisation,
  ) async {
    final l10n = context.l10n;
    final commands = ref.read(organisationCommandsProvider);
    final requestId = newRequestId();
    final proposed = ref.read(houseCountryProposalProvider);
    // Read once as the form opens: the app sets it at start and it never changes while a form is open.
    final countryNotice = ref.read(countryChoiceNoticeProvider);
    // #5115 -- a proposal the catalogue does not list is no proposal: the visible, editable first choice
    var country = CountryCatalog.lookup(proposed) ?? CountryCatalog.countries.first;
    final language = proposedHouseLanguage(country.code);
    var timezone = country.defaultTimezone;
    final fields = FormControllers({
      'name': '',
      'country': country.code,
      'currency': country.currencyCode,
      'language': language,
    });
    String? created;
    final done = await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.houseAddTitle,
        submitLabel: l10n.houseAddSubmit,
        submitKey: const ValueKey('house-add-submit'),
        onDispose: fields.dispose,
        validate: () => _houseFieldErrors(l10n, fields, country),
        onSubmit: () async {
          final answer = await commands.createHouse((
            organisationId: organisation.id,
            name: fields['name'].text.trim(),
            country: country.code,
            currency: fields['currency'].text.trim().toUpperCase(),
            timezone: timezone,
            language: fields['language'].text,
            requestId: requestId,
          ));
          if (answer.refused case final refused?) {
            return organisationRefusalText(l10n, refused);
          }
          created = answer.workspaceId;
          return null;
        },
        builder: (context, refresh) => [
          // A house is a business of its own: its country is one a business may be based in.
          CountryField(
            controller: fields['country'],
            label: l10n.workspaceCountryLabel,
            fieldKey: 'country',
            textKey: const ValueKey('house-add-country'),
            onPicked: (code) {
              final next = CountryCatalog.lookup(code);
              if (next == null) return;
              final proposal = houseProposalAfter(
                country,
                next,
                currency: fields['currency'].text,
                timezone: timezone,
                language: fields['language'].text,
              );
              fields['currency'].text = proposal.currency;
              fields['language'].text = proposal.language;
              timezone = proposal.timezone;
              country = next;
              refresh();
            },
          ),
          // A house abroad is a business of its own in that country: what its filing and e-invoicing can do here is
          // shown while the country is still a choice, not after the legal entity exists.
          if (countryNotice != null) ...[
            const FormGap.small(),
            KeyedSubtree(key: ValueKey('house-add-coverage-${country.code}'), child: countryNotice(country.code)),
          ],
          const FormGap(),
          CurrencyField(
            controller: fields['currency'],
            label: l10n.workspaceCurrencyLabel,
            fieldKey: 'currency',
            textKey: const ValueKey('house-add-currency'),
          ),
          const FormGap(),
          OutlinedButton.icon(
            key: const ValueKey('house-add-timezone'),
            icon: const Icon(Icons.schedule),
            label: Text(l10n.houseAddTimezone(timezone)),
            onPressed: () async {
              final picked = await showTimeZonePicker(
                context,
                current: timezone,
                now: ref.read(clockProvider).now(),
              );
              if (picked == null) return;
              timezone = picked;
              refresh();
            },
          ),
          const FormGap(),
          MasterDataField(
            controller: fields['language'],
            label: l10n.houseAddLanguage,
            fieldKey: 'language',
            textKey: const ValueKey('house-add-language'),
            options: [
              for (final code in _houseLanguages)
                MasterDataOption(
                  code: code,
                  name: localizedLanguageName(l10n, code),
                ),
            ],
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('house-add-name'),
            controller: fields['name'],
            fieldKey: 'name',
            label: l10n.houseAddName,
            maxLength: TextLimits.houseName,
          ),
          const FormGap(),
          // Before the button: what travels, what arrives to be priced,
          // what does not.
          Text(l10n.houseAddCarried, key: const ValueKey('house-add-carried')),
          const FormGap.small(),
          Text(l10n.houseAddToPrice),
          const FormGap.small(),
          Text(l10n.houseAddNotCarried),
        ],
      ),
    );
    return done ? created : null;
  }
}
