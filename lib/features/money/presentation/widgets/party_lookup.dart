// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Find by VAT number" in the form of a business: the button beside the number, what the registry's answer filled in
// and where each value came from, for as long as the form is open. A customer's form and a supplier's use it alike.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/ui/party_fields.dart';
import '../../../../core/ui/postal_address_fields.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/company_lookup.dart';
import '../../domain/party_prefill.dart';
import 'supplier_lookup_dialog.dart';
import 'supplier_save_step.dart' show SupplierLabel, supplierOwnLabel;

/// Fills a business's fields from the registry and remembers which of them it filled, until the form changes them.
class PartyLookup {
  PartyLookup(this._party) {
    for (final key in _keys.values) {
      _party.fields[key].addListener(_edited);
    }
  }

  /// The key of the field each value of a registry stands in.
  static const _keys = {
    PartyField.vatId: PartyFields.vat,
    PartyField.name: PartyFields.name,
    PartyField.street: PostalAddressFields.street,
    PartyField.postalCode: PostalAddressFields.postalCode,
    PartyField.city: PostalAddressFields.city,
    PartyField.country: PostalAddressFields.country,
  };

  final PartyFields _party;

  /// Redraws the form the answer was put into.
  VoidCallback? _redraw;

  /// The registry's answer under review, when the form was filled by one.
  PartyPrefill? _prefill;

  /// What the answer put into each field, by field key: a field that holds something else was edited since.
  Map<String, String> _filled = const {};

  /// The fields edited since, by field key.
  Set<String> _changed = const {};

  /// The fields that hold something else than the answer put there.
  Set<String> get _differing => {
    for (final e in _filled.entries)
      if (_party.fields[e.key].text != e.value) e.key,
  };

  /// A field changed: its line says so, and says the source again when the value is restored.
  void _edited() {
    if (_prefill == null) return;
    final now = _differing;
    if (now.length == _changed.length && now.containsAll(_changed)) return;
    _changed = now;
    _redraw?.call();
  }

  /// Asks the registry from [context] for [workspaceId] and puts its answer, or what was typed to go on by hand, into
  /// the fields; [redraw] draws the form again, [labelOf] names a supplier already there. Answers the supplier of [existing] that already carries the number when
  /// the person chose to open that one, else null.
  Future<Supplier?> ask(
    BuildContext context, {
    required String workspaceId,
    required VoidCallback redraw,
    List<Supplier> existing = const [],
    SupplierLabel labelOf = supplierOwnLabel,
  }) async {
    final typed = _party.read();
    final outcome = await showPartyLookupDialog(context, workspaceId: workspaceId, typed: typed, existing: existing, labelOf: labelOf);
    if (outcome == null || !context.mounted) return null;
    _redraw = redraw;
    switch (outcome) {
      case PartyLookupExisting(:final supplier):
        return supplier;
      case PartyLookupManual(:final countryCode, :final identifier):
        final a = typed.address;
        _party.fill(
          PartyValues(
            name: typed.name,
            vatId: identifier,
            address: (
              street: a.street,
              postalCode: a.postalCode,
              city: a.city,
              country: countryCode,
              subdivision: countryCode == a.country ? a.subdivision : '',
            ),
          ),
        );
      case PartyLookupReviewed(:final prefill):
        // set down after the fields are filled, so filling them is not taken for an edit
        _prefill = null;
        _party.fill(prefill.party);
        _prefill = prefill;
        _filled = {for (final key in _keys.values) key: _party.fields[key].text};
        _changed = const {};
    }
    redraw();
    return null;
  }

  /// Where the value of the field [key] came from; null for one the registry says nothing about.
  String? helper(AppLocalizations l10n, String key) {
    final prefill = _prefill;
    if (prefill == null) return null;
    final provider = supplierLookupProviderName(l10n, prefill.result.providerId);
    final field = _keys.entries.where((e) => e.value == key).firstOrNull?.key;
    final came = prefill.provenance[field];
    return switch (came != null && _changed.contains(key) ? FieldProvenance.userEdited : came) {
      null => null,
      FieldProvenance.retrieved => l10n.supplierFieldRetrieved(provider),
      FieldProvenance.validated => l10n.supplierFieldValidated(provider),
      FieldProvenance.notReturned => l10n.supplierFieldNotReturned,
      FieldProvenance.userEdited => l10n.supplierFieldEdited,
    };
  }

  /// The verdict above the fields it filled; null while none did.
  Widget? get review => switch (_prefill) {
    null => null,
    final prefill => PartyReviewHeader(prefill: prefill),
  };
}

/// The button under the VAT number that asks the registry; [onPressed] is null while the form saves.
class PartyFindButton extends StatelessWidget {
  const PartyFindButton({super.key, required this.buttonKey, required this.onPressed});

  /// Names the button itself, for the tests and the task recorder.
  final ValueKey<String> buttonKey;

  final Future<void> Function(BuildContext context)? onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: FilledButton.tonalIcon(
      key: buttonKey,
      onPressed: switch (onPressed) {
        null => null,
        final ask => () => unawaited(ask(context)),
      },
      icon: const Icon(Icons.travel_explore_outlined),
      label: Text(context.l10n.supplierLookupFind),
    ),
  );
}

/// The verdict of the registry lookup the form was filled by, its source and its time, read as one
/// announcement.
class PartyReviewHeader extends StatelessWidget {
  const PartyReviewHeader({super.key, required this.prefill});

  /// The registry's answer under review.
  final PartyPrefill prefill;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final result = prefill.result;
    final at = result.lookedUpAt;
    final provider = supplierLookupProviderName(l10n, result.providerId);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            key: const ValueKey('supplier-review-status'),
            supplierLookupStatusText(l10n, result),
            style: theme.textTheme.titleSmall,
          ),
          if (at != null)
            Text(
              key: const ValueKey('supplier-review-source'),
              l10n.supplierLookupSource(
                provider,
                appFormatOf(context).dateTime(at),
              ),
              style: theme.textTheme.bodySmall,
            ),
          Text(
            result.retrieval == LookupRetrieval.notReturned
                ? l10n.supplierLookupNothingReturned
                : l10n.supplierLookupReviewHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
