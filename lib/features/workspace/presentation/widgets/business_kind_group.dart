// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kinds of business as radio buttons, each with its name and its line; and the type of a shop. The sheet of a business and
// its creation show them the same way.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_kind_choice.dart';
import '../../domain/known_business_kind.dart';
import '../business_kind_names.dart';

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

/// One kind out of [codes].
class BusinessKindGroup extends StatelessWidget {
  const BusinessKindGroup({
    required this.codes,
    required this.chosen,
    required this.onChosen,
    this.underChosen,
    this.autofocus = false,
    super.key,
  });

  final List<String> codes;

  /// The code of the kind chosen; null while there is none.
  final String? chosen;

  /// A press on another kind.
  final ValueChanged<String> onChosen;

  /// What is asked directly under the chosen kind.
  final Widget? underChosen;

  /// Whether the chosen row, or the first one, takes the focus.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.businessKindTitle,
      child: RadioGroup<String>(
        key: const ValueKey('business-kind-group'),
        groupValue: chosen,
        onChanged: (code) {
          if (code != null && code != chosen) onChosen(code);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, code) in codes.indexed) ...[
              RadioRow<String>(
                key: ValueKey('business-kind-$code'),
                value: code,
                autofocus: autofocus && (chosen == null ? i == 0 : code == chosen),
                title: Text(businessKindNameOrCode(l10n, code)),
                subtitle: Text(_kindDescription(l10n, code)),
              ),
              // a control of its own: without it a screen reader hears its name as part of the group's
              if (underChosen case final asked? when code == chosen)
                Semantics(container: true, explicitChildNodes: true, child: asked),
            ],
          ],
        ),
      ),
    );
  }
}

/// The type of a shop.
class ShopTypeField extends StatelessWidget {
  const ShopTypeField({required this.type, required this.onChanged, super.key});

  /// The type as stored.
  final String type;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDropdownField<String>(
      key: const ValueKey('business-kind-shop-type'),
      label: l10n.settingLabelBusinessShopType,
      value: type,
      items: [for (final t in shopTypesFor(type)) (t, shopTypeLabel(l10n, t))],
      onChanged: (v) => onChanged(v ?? type),
    );
  }
}
