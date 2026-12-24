// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is chosen on "What kind of business is it?": the kinds as radio buttons, the further kinds as boxes, the type of a
// shop, and the places in use that are kept. The lists of what comes on and goes off follow (business_kind_lists.dart).
import 'package:flutter/material.dart';

import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_kind_choice.dart';
import '../../domain/known_business_kind.dart';
import '../../domain/workspace_feature.dart';
import '../business_kind_names.dart';
import 'business_kind_lists.dart';

/// The name of the kind [code] (the code itself for a kind this app does not know yet: the owner chooses among codes, a
/// card never shows one).
String businessKindNameOrCode(AppLocalizations l10n, String code) => businessKindLabel(l10n, code) ?? code;

/// The line under the name of the kind [code].
String _kindDescription(AppLocalizations l10n, String code) => switch (KnownBusinessKind.fromCode(code)) {
  KnownBusinessKind.coworking => l10n.businessKindDescCoworking,
  KnownBusinessKind.studio => l10n.businessKindDescStudio,
  KnownBusinessKind.practice => l10n.businessKindDescPractice,
  KnownBusinessKind.salon => l10n.businessKindDescSalon,
  KnownBusinessKind.freelancer => l10n.businessKindDescFreelancer,
  KnownBusinessKind.shop => l10n.businessKindDescShop,
  KnownBusinessKind.service => l10n.businessKindDescService,
  KnownBusinessKind.association => l10n.businessKindDescAssociation,
  null => '',
};

/// The fields of the kind sheet for [choice]; [refresh] draws them again after a choice.
List<Widget> businessKindFields(AppLocalizations l10n, BusinessKindChoice choice, VoidCallback refresh) => [
  Semantics(
    container: true,
    explicitChildNodes: true,
    label: l10n.businessKindTitle,
    child: RadioGroup<String>(
      key: const ValueKey('business-kind-group'),
      groupValue: choice.kind,
      onChanged: (code) {
        if (code == null || code == choice.kind) return;
        choice.choose(code);
        refresh();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final k in choice.kinds)
            RadioRow<String>(
              key: ValueKey('business-kind-${k.code}'),
              value: k.code,
              title: Text(businessKindNameOrCode(l10n, k.code)),
              subtitle: Text(_kindDescription(l10n, k.code)),
            ),
        ],
      ),
    ),
  ),
  const Divider(),
  FormSection(
    title: l10n.businessKindMoreTitle,
    children: [
      for (final k in choice.kinds)
        if (k.code != choice.kind)
          CheckboxListTile(
            key: ValueKey('business-kind-more-${k.code}'),
            value: choice.more.contains(k.code),
            title: Text(businessKindNameOrCode(l10n, k.code)),
            onChanged: (_) {
              choice.toggleMore(k.code);
              refresh();
            },
          ),
    ],
  ),
  if (choice.isShop)
    AppDropdownField<String>(
      key: const ValueKey('business-kind-shop-type'),
      label: l10n.settingLabelBusinessShopType,
      value: choice.shopType,
      items: [for (final t in shopTypesFor(choice.shopType)) (t, shopTypeLabel(l10n, t))],
      onChanged: (v) {
        choice.shopType = v ?? choice.shopType;
        refresh();
      },
    ),
  const Divider(),
  // places in use are kept unless the owner unticks them; switching off hides and never deletes
  if (choice.placesAtStake) ...[
    CheckboxListTile(
      key: const ValueKey('business-kind-keep-places'),
      value: choice.kept.contains(WorkspaceFeature.placeBooking),
      title: Text(l10n.businessKindKeepPlaces(choice.floors)),
      onChanged: (_) {
        choice.togglePlaces();
        refresh();
      },
    ),
    Text(l10n.businessKindHidesNeverDeletes, key: const ValueKey('business-kind-hides-never-deletes')),
  ],
  BusinessKindLists(choice: choice, refresh: refresh),
];
