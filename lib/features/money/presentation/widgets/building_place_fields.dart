// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a building stands that is worked on, and who owes the VAT there: asked on a project and on an invoice line.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/country_field.dart';

/// The country of a building, starting with the business's own, and below it, for a building abroad, whether the customer
/// owes the VAT there.
class BuildingPlaceFields extends StatefulWidget {
  const BuildingPlaceFields({
    super.key,
    required this.home,
    required this.country,
    required this.customerOwes,
    required this.onChanged,
    required this.keyPrefix,
    this.fieldKey,
    this.countryError,
    this.owesError,
    this.enabled = true,
  });

  /// The country the business is in.
  final String home;

  /// The country the building stands in; null while it stands at home.
  final String? country;

  /// Whether the business said that the customer owes the VAT there.
  final bool customerOwes;

  /// Told what holds now. Another country comes with no word about the VAT: it was given for the country before.
  final void Function(String? country, {required bool owes}) onChanged;

  /// Leads the keys of the two controls.
  final String keyPrefix;

  /// The key a form says the problem of the country under; null where [countryError] says it.
  final String? fieldKey;

  /// What is wrong with the country, and with the word about the VAT; null for nothing.
  final String? countryError, owesError;
  final bool enabled;

  @override
  State<BuildingPlaceFields> createState() => _BuildingPlaceFieldsState();
}

/// Keeps the text of the country field while the form around it is drawn again.
class _BuildingPlaceFieldsState extends State<BuildingPlaceFields> {
  late final _country = TextEditingController(text: _shown);

  /// The country in the field: the building's, else the business's own.
  String get _shown => widget.country ?? widget.home;

  @override
  void didUpdateWidget(BuildingPlaceFields old) {
    super.didUpdateWidget(old);
    // only what came from outside is written: the field may hold a text that was not taken yet
    if ((old.country ?? old.home) != _shown && _country.text != _shown) _country.text = _shown;
  }

  @override
  void dispose() {
    _country.dispose();
    super.dispose();
  }

  /// Takes [text], the country the field came to rest on. An emptied field stands for the business's own country again.
  void _take(String text) {
    final home = text.isEmpty || text.toUpperCase() == widget.home.toUpperCase();
    if (text.isEmpty) _country.text = widget.home;
    final country = home ? null : text;
    if (country != widget.country) widget.onChanged(country, owes: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CountryField(
          controller: _country,
          fieldKey: widget.fieldKey,
          textKey: ValueKey('${widget.keyPrefix}-country'),
          list: CountryList.postal,
          helper: l10n.buildingPlaceCountry,
          error: widget.countryError,
          enabled: widget.enabled,
          onSettled: _take,
        ),
        if (widget.country != null) ...[
          SwitchListTile(
            key: ValueKey('${widget.keyPrefix}-owes'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.buildingPlaceOwes),
            subtitle: Text(l10n.buildingPlaceOwesWhy),
            value: widget.customerOwes,
            onChanged: widget.enabled ? (owes) => widget.onChanged(widget.country, owes: owes) : null,
          ),
          if (widget.owesError case final error?)
            Semantics(liveRegion: true, child: Text(error, style: TextStyle(color: colors.error))),
        ],
      ],
    );
  }
}
