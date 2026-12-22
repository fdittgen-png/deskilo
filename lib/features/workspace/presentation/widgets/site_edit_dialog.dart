// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dialog that edits one site: the part every business is entered in
// (core's party_fields.dart), its registration, and for a site that is its own
// legal entity, its VAT number and exemption.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart' show FieldPairMetrics;
import '../../../../core/ui/party_fields.dart';
import '../../../../core/ui/postal_address_fields.dart';
import '../../domain/site.dart';

/// What the dialog decided: the site to save, or that it is to be deleted.
typedef SiteEditResult = ({bool delete, Site draft});

/// Edits [site], or a new one in [workspaceId] when it is null.
class SiteEditDialog extends StatefulWidget {
  const SiteEditDialog({
    super.key,
    required this.site,
    required this.workspaceId,
    required this.workspaceCountry,
  });

  final Site? site;
  final String workspaceId;
  final String workspaceCountry;

  @override
  State<SiteEditDialog> createState() => _SiteEditDialogState();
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

class _SiteEditDialogState extends State<SiteEditDialog> {
  late final Site? _site = widget.site;

  /// The site as the dialog opened with it; a new one starts in the workspace's country.
  late final PartyValues _start = switch (_site) {
    null => PartyValues.startingIn(widget.workspaceCountry),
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
  late final _fields = FormControllers({
    ...PartyFields.texts(_start),
    _legal: _site?.legalId ?? '',
    _exemption: _site?.taxExemptionReason ?? '',
  });
  late final _party = PartyFields(
    _fields,
    keys: _partyKeys,
    start: _start,
    list: CountryList.operating,
  );

  /// Why the site was not saved, by field.
  FieldErrors _errors = const {};

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// The site as entered.
  Site get _draft {
    final party = _party.read();
    return Site(
      id: _site?.id ?? '',
      workspaceId: widget.workspaceId,
      name: party.name,
      street: party.address.street,
      postalCode: party.address.postalCode,
      city: party.address.city,
      countryCode: party.address.country.toUpperCase(),
      subdivision: party.address.subdivision,
      legalId: _fields.text(_legal),
      vatId: party.vatId,
      taxExemptionReason: _fields.text(_exemption),
      isDefault: _site?.isDefault ?? false,
      sortOrder: _site?.sortOrder ?? 0,
    );
  }

  /// What keeps the site from being saved, by field: a missing name, then what does not fit in its address.
  FieldErrors _problems(Site draft) {
    final l10n = context.l10n;
    // a country that is picked is one of the catalogue; one stored before stays as it is until changed
    final unlisted = draft.countryCode != _start.address.country && !isKnownOrEmptyCountry(draft.countryCode);
    return {
      if (draft.name.isEmpty) PartyFields.name: l10n.siteNameMissing,
      if (unlisted) PostalAddressFields.country: l10n.masterDataUnlisted else ..._party.problems(l10n),
    };
  }

  /// Closes with the site as entered, or shows under the fields why it cannot be saved.
  void _save() {
    final draft = _draft;
    final problems = _problems(draft);
    if (problems.isNotEmpty) {
      setState(() => _errors = problems);
      return;
    }
    Navigator.of(context).pop<SiteEditResult>((delete: false, draft: draft));
  }

  /// A field was edited: what was said under it no longer holds.
  void _edited(String key) => setState(() => _errors = {..._errors}..remove(key));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final site = _site;
    // the default site stands for the business, whose numbers are kept with it
    final ownEntity = !(site?.isDefault ?? false);
    final hint = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: Text(site == null ? l10n.sitesAdd : site.name),
      content: SizedBox(
        // a set width: the dialog would ask the paired fields for theirs, which they only know once laid out
        width: FieldPairMetrics.pairMinWidth,
        child: SingleChildScrollView(
          child: FormErrorsScope(
            errors: _errors,
            onEdit: _edited,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._party.widgets(
                  l10n,
                  () => setState(() {}),
                  nameLabel: l10n.siteName,
                  extras: FieldExtras(errors: _errors),
                  asksVat: ownEntity,
                  slots: PartySlots(belowVat: Text(l10n.siteRegistrationHint, style: hint)),
                ),
                const FormGap(),
                AppTextField(
                  key: const ValueKey('site-legal'),
                  controller: _fields[_legal],
                  label: l10n.siteLegalId,
                ),
                if (ownEntity) ...[
                  const FormGap(),
                  AppTextField(
                    key: const ValueKey('site-exemption'),
                    controller: _fields[_exemption],
                    label: l10n.siteExemptionReason,
                  ),
                ],
                if (ownEntity && site != null) ...[
                  const FormGap(),
                  Text(l10n.siteDeleteHint, style: hint),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (ownEntity && site != null)
          TextButton(
            key: const ValueKey('site-delete'),
            onPressed: () =>
                Navigator.of(context)
                    .pop<SiteEditResult>((delete: true, draft: site)),
            child: Text(l10n.siteDelete),
          ),
        TextButton(
          key: const ValueKey('sites-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('site-save'),
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
