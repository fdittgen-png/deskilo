// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one site: the part every business is entered in (core's
// party_fields.dart), its registration, and for a site that is its own legal
// entity, its VAT number and exemption. It opens as every form does: a sheet on
// a phone, a dialog on a tablet, a side panel at the desk.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/party_fields.dart';
import '../../../../core/ui/postal_address_fields.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/site.dart';

/// What the form decided: the site to save, or that it is to be deleted.
typedef SiteEditResult = ({bool delete, Site draft});

/// Opens the form of [site], or of a new one in [workspaceId] when it is null, and resolves with what was decided;
/// null when it was left. A new site starts at [home], the address of the business.
Future<SiteEditResult?> showSiteForm(
  BuildContext context, {
  required Site? site,
  required String workspaceId,
  required PostalAddress home,
}) async {
  final form = _SiteForm(site: site, workspaceId: workspaceId, home: home);
  final l10n = context.l10n;
  // the kit's form answers whether it was submitted; what it decided is read from the form itself
  await showAppFormSheet(
    context,
    AppFormSheet(
      title: site == null ? l10n.sitesAdd : site.name,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('site-save'),
      onDispose: form.dispose,
      validate: () => form.problems(l10n),
      onSubmit: form.submit,
      builder: form.widgets,
    ),
  );
  return form.result;
}

/// The widget keys of the part every business is entered in, as the recorder and the tests drive them here.
const PartyKeys _partyKeys = (
  vat: 'site-vat',
  name: 'site-name',
  address: (
    street: 'site-street',
    postalCode: 'site-postal',
    city: 'site-city',
    country: 'site-country',
    region: 'site-region',
  ),
);

/// The controllers of what only a site's form holds.
const _legal = 'legal';
const _exemption = 'exemption';

/// One site being entered: its fields, its rules and what was decided.
class _SiteForm {
  _SiteForm({required this.site, required this.workspaceId, required PostalAddress home})
    : _start = switch (site) {
        null => PartyValues(address: home),
        final s => PartyValues(
          name: s.name,
          vatId: s.vatId,
          address: (
            street: s.street,
            postalCode: s.postalCode,
            city: s.city,
            country: s.countryCode,
            subdivision: s.subdivision,
          ),
        ),
      };

  /// The site as stored; null for a new one.
  final Site? site;
  final String workspaceId;

  /// What the form opened with. An address left as it was is never refused, so a new site at the business's own
  /// address is saved even where that address lacks a region.
  final PartyValues _start;
  late final _fields = FormControllers({
    ...PartyFields.texts(_start),
    _legal: site?.legalId ?? '',
    _exemption: site?.taxExemptionReason ?? '',
  });
  late final _party = PartyFields(
    _fields,
    keys: _partyKeys,
    start: _start,
    list: CountryList.operating,
  );

  /// What was decided; null until then.
  SiteEditResult? result;

  /// Whether the site is a legal entity of its own. The default site stands for the business, whose numbers are kept
  /// with it.
  bool get _ownEntity => !(site?.isDefault ?? false);

  /// The site as entered.
  Site get _draft {
    final party = _party.read();
    return Site(
      id: site?.id ?? '',
      workspaceId: workspaceId,
      name: party.name,
      street: party.address.street,
      postalCode: party.address.postalCode,
      city: party.address.city,
      countryCode: party.address.country.toUpperCase(),
      subdivision: party.address.subdivision,
      legalId: _fields.text(_legal),
      vatId: party.vatId,
      taxExemptionReason: _fields.text(_exemption),
      isDefault: site?.isDefault ?? false,
      sortOrder: site?.sortOrder ?? 0,
    );
  }

  /// What keeps the site from being saved, by field: a missing name, then what does not fit in its address.
  FieldErrors problems(AppLocalizations l10n) {
    final draft = _draft;
    // a country that is picked is one of the catalogue; one stored before stays as it is until changed
    final unlisted = draft.countryCode != _start.address.country && !isKnownOrEmptyCountry(draft.countryCode);
    return {
      if (draft.name.isEmpty) PartyFields.name: l10n.siteNameMissing,
      if (unlisted) PostalAddressFields.country: l10n.masterDataUnlisted else ..._party.problems(l10n),
    };
  }

  /// Decides for the site as entered; it never refuses, since the page saves it.
  Future<String?> submit() async {
    result = (delete: false, draft: _draft);
    return null;
  }

  /// Decides to delete [stored] and closes the form, whatever was typed in it.
  void _delete(BuildContext context, Site stored) {
    result = (delete: true, draft: stored);
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(false);
  }

  /// One text field that only a site's form has.
  Widget _own(ValueKey<String> widgetKey, String key, String label) =>
      AppTextField(key: widgetKey, controller: _fields[key], label: label);

  /// The fields, in the order they are asked; [refresh] redraws the form after a choice.
  List<Widget> widgets(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    final hint = Theme.of(context).textTheme.bodySmall;
    return [
      ..._party.widgets(
        l10n,
        refresh,
        nameLabel: l10n.siteName,
        asksVat: _ownEntity,
        slots: PartySlots(belowVat: Text(l10n.siteRegistrationHint, style: hint)),
      ),
      const FormGap(),
      _own(const ValueKey('site-legal'), _legal, l10n.siteLegalId),
      if (_ownEntity) ...[
        const FormGap(),
        _own(const ValueKey('site-exemption'), _exemption, l10n.siteExemptionReason),
      ],
      if (site case final stored? when _ownEntity) ...[
        const FormGap(),
        Text(l10n.siteDeleteHint, style: hint),
        const FormGap.small(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('site-delete'),
            onPressed: () => _delete(context, stored),
            child: Text(l10n.siteDelete),
          ),
        ),
      ],
    ];
  }

  /// Releases the controllers.
  void dispose() => _fields.dispose();
}
