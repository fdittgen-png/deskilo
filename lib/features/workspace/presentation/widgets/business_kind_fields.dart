// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is chosen on "What kind of business is it?": the kinds as radio buttons, the further kinds as boxes, the type of a
// shop, and the places in use that are kept. The lists of what comes on and goes off follow (business_kind_lists.dart).
import 'package:flutter/material.dart';

import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_kind_choice.dart';
import '../../domain/workspace_feature.dart';
import 'business_kind_group.dart';
import 'business_kind_lists.dart';

/// The fields of the kind sheet for [choice]; [refresh] draws them again after a choice.
List<Widget> businessKindFields(AppLocalizations l10n, BusinessKindChoice choice, VoidCallback refresh) => [
  BusinessKindGroup(
    codes: [for (final k in choice.kinds) k.code],
    chosen: choice.kind,
    onChosen: (code) {
      choice.choose(code);
      refresh();
    },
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
    ShopTypeField(
      type: choice.shopType,
      // recorder-key-exempt: a section, not a control; its field carries the key
      onChanged: (type) {
        choice.shopType = type;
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
