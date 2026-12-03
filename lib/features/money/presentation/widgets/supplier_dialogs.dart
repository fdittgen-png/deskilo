// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The supplier form: a task (a sheet on a phone, a dialog on a tablet, a
// panel beside the suppliers at the desk) with the fields in three named
// groups, Find company details above them, and the save step
// (supplier_save_step.dart), which saves while the form is open.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/address_region_field.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_submit_keys.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/company_lookup.dart';
import '../../domain/supplier_prefill.dart';
import 'supplier_lookup_dialog.dart';
import 'supplier_save_step.dart';

/// What the supplier form was closed with.
sealed class SupplierDialogResult {
  const SupplierDialogResult();
}

/// The supplier was saved under [id].
class SupplierDialogSaved extends SupplierDialogResult {
  const SupplierDialogSaved(this.id);

  final String id;
}

/// A supplier already there (by identifier, or chosen from the caution
/// about a same name): open that one instead.
class SupplierDialogOpenExisting extends SupplierDialogResult {
  const SupplierDialogOpenExisting(this.supplier);

  final Supplier supplier;
}

/// Asks for a supplier's master data and saves it with [onSave] (the id
/// saved, or null when nothing was sent); null when cancelled. With
/// [lookupWorkspaceId] the form offers Find company details, which fills
/// the fields from a registry for review; [existing] is what the duplicate
/// checks read.
Future<SupplierDialogResult?> showSupplierDialog(
  BuildContext context,
  Supplier? supplier, {
  required Future<String?> Function(SupplierDraft draft) onSave,
  required TaxReferenceSet reference,
  String? lookupWorkspaceId,
  List<Supplier> existing = const [],
}) => showTask<SupplierDialogResult>(
  context,
  size: TaskSize.standard,
  builder: (_) => _SupplierDialog(
    supplier: supplier,
    onSave: onSave,
    lookupWorkspaceId: lookupWorkspaceId,
    existing: existing,
    reference: reference,
  ),
);

abstract final class _SupplierFormMetrics {
  // content-fit: a postal code and a city on one line, each wide enough for its label and a value; in a
  // narrower form the two follow each other
  static const double pairMinWidth = 400;

  /// The postal code is the shorter of the two.
  static const int postalFlex = 2;
  static const int cityFlex = 3;
}

/// The form's field keys → the widget keys the recorder and the tests
/// drive, in the order the fields appear.
const _widgetKeys = {
  'name': 'supplier-name',
  'number': 'supplier-number',
  'taxId': 'supplier-tax-id',
  'street': 'supplier-street',
  'postalCode': 'supplier-postal',
  'city': 'supplier-city',
  'countryCode': 'supplier-country',
  'contact': 'supplier-contact',
};

class _SupplierDialog extends StatefulWidget {
  const _SupplierDialog({
    required this.supplier,
    required this.onSave,
    required this.lookupWorkspaceId,
    required this.existing,
    required this.reference,
  });

  final Supplier? supplier;
  final Future<String?> Function(SupplierDraft draft) onSave;
  final String? lookupWorkspaceId;
  final List<Supplier> existing;
  final TaxReferenceSet reference;

  @override
  State<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends State<_SupplierDialog> {
  late final SupplierDraft _start = widget.supplier == null
      ? const SupplierDraft(name: '')
      : SupplierDraft.of(widget.supplier!);
  late final FormControllers _fields = FormControllers({
    'name': _start.name,
    'number': _start.number,
    'taxId': _start.taxId,
    'street': _start.street,
    'postalCode': _start.postalCode,
    'city': _start.city,
    'countryCode': _start.countryCode,
    'contact': _start.contact,
  });
  late bool _group = _start.taxIdKind == SupplierIdKind.vatGroup;

  /// #3649 -- the region of the address, and why it cannot be saved.
  late String _region = _start.subdivision;
  String? _regionError;

  /// The registry's answer under review, when the form was filled by one.
  SupplierPrefill? _prefill;

  /// Where each field's value came from; a field the person changes after
  /// the lookup moves to [FieldProvenance.userEdited] and back when the
  /// retrieved value is restored.
  Map<String, FieldProvenance> _provenance = const {};
  Map<String, String> _filled = const {};

  /// What the save step says, and whether it is under way.
  late final SupplierSaveStep _step = SupplierSaveStep(
    existing: widget.existing,
    onSave: widget.onSave,
    reference: widget.reference,
  );

  /// Where the save step's words are, scrolled into view when they change.
  final _statusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    for (final key in _widgetKeys.keys) {
      _fields[key].addListener(_onEdited);
    }
    _step.addListener(_onStep);
  }

  void _onStep() => setState(() {});

  @override
  void dispose() {
    _fields.dispose();
    _step.dispose();
    super.dispose();
  }

  void _onEdited() {
    _step.edited(_draft());
    final prefill = _prefill;
    if (prefill == null) return;
    final next = <String, FieldProvenance>{};
    for (final entry in prefill.provenance.entries) {
      final unchanged = _fields[entry.key].text == _filled[entry.key];
      next[entry.key] = unchanged ? entry.value : FieldProvenance.userEdited;
    }
    if (next.toString() != _provenance.toString()) {
      setState(() => _provenance = next);
    }
  }

  SupplierDraft _draft() => SupplierDraft(
    id: _start.id,
    name: _fields.text('name'),
    number: _fields.text('number'),
    taxId: _fields.text('taxId'),
    taxIdKind: _group ? SupplierIdKind.vatGroup : SupplierIdKind.vat,
    street: _fields.text('street'),
    postalCode: _fields.text('postalCode'),
    city: _fields.text('city'),
    countryCode: _fields.text('countryCode'),
    subdivision: regionCode(_region),
    contact: _fields.text('contact'),
  );

  Future<void> _lookup() async {
    final outcome = await showSupplierLookupDialog(
      context,
      workspaceId: widget.lookupWorkspaceId!,
      existing: widget.existing,
      countryCode: _fields.text('countryCode'),
      identifier: _fields.text('taxId'),
      base: _draft(),
    );
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case SupplierLookupExisting(:final supplier):
        _open(supplier);
      case SupplierLookupManual(:final countryCode, :final identifier):
        _fields['countryCode'].text = countryCode;
        _fields['taxId'].text = identifier;
      case SupplierLookupReviewed(:final prefill):
        _apply(prefill);
    }
  }

  void _apply(SupplierPrefill prefill) {
    final d = prefill.draft;
    final values = {
      'name': d.name,
      'taxId': d.taxId,
      'street': d.street,
      'postalCode': d.postalCode,
      'city': d.city,
      'countryCode': d.countryCode,
    };
    // filled by the registry, not typed: still work a way out asks about
    TaskSession.maybeOf(context)?.markChanged();
    setState(() {
      _prefill = prefill;
      _provenance = {...prefill.provenance};
      _filled = values;
      _region = d.subdivision;
    });
    // After the state holds the answer, so the listeners compare against it.
    values.forEach((key, value) => _fields[key].text = value);
  }

  String? _helper(AppLocalizations l10n, String key, {String? otherwise}) {
    final prefill = _prefill;
    if (prefill == null) return otherwise;
    final provider = supplierLookupProviderName(l10n, prefill.result.providerId);
    return switch (_provenance[key]) {
      null => otherwise,
      FieldProvenance.retrieved => l10n.supplierFieldRetrieved(provider),
      FieldProvenance.validated => l10n.supplierFieldValidated(provider),
      FieldProvenance.notReturned => l10n.supplierFieldNotReturned,
      FieldProvenance.userEdited => l10n.supplierFieldEdited,
    };
  }

  Widget _field(
    AppLocalizations l10n,
    String key,
    String label, {
    required int maxLength,
    String? helper,
    bool autofocus = false,
  }) => AppTextField(
    key: ValueKey(_widgetKeys[key]!),
    controller: _fields[key],
    label: label,
    helper: _helper(l10n, key, otherwise: helper),
    error: key == _nameField ? _step.value.nameError : null,
    autofocus: autofocus,
    enabled: !_step.value.busy,
    maxLength: maxLength,
  );

  /// Says [text] to a screen reader and brings the save step's words into
  /// view, which sit under the last field of a form that may be scrolled.
  void _announce(String text) {
    if (!mounted) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _statusKey.currentContext;
      if (shown != null && shown.mounted) {
        unawaited(Scrollable.ensureVisible(shown));
      }
    });
  }

  /// #3649 -- the region is checked once the address is edited: a supplier
  /// stored before its country asked for one keeps saving as it is.
  String? _regionProblem(SupplierDraft draft) {
    final start = _start;
    final edited =
        start.id == null ||
        draft.street != start.street ||
        draft.postalCode != start.postalCode ||
        draft.city != start.city ||
        draft.countryCode != start.countryCode ||
        draft.subdivision != start.subdivision;
    if (!edited) return null;
    final refusal = postalLayoutOf(draft.countryCode).regionRefusal(draft.subdivision);
    return refusal == null ? null : regionRefusalText(context.l10n, refusal);
  }

  /// The one place the region and its refusal change.
  void _setRegion(String region, {String? error}) => setState(() {
    _region = region;
    _regionError = error;
  });

  /// A choice of the form (not a typed text) was changed: leaving asks first.
  void _chosen(VoidCallback change) {
    TaskSession.maybeOf(context)?.markChanged();
    setState(change);
  }

  /// Closes the task with [result]; what was typed is not asked about, the person chose this way out.
  void _done(SupplierDialogResult result) {
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(result);
  }

  Future<void> _submit() async {
    // Save answers under the fields: the keyboard and a field's open list of choices give way to it
    FocusManager.instance.primaryFocus?.unfocus();
    final region = _regionProblem(_draft());
    if (region != null) {
      _setRegion(_region, error: region);
      _announce(region);
      return;
    }
    final id = await _step.submit(
      _draft(),
      context.l10n,
      announce: _announce,
    );
    if (!mounted || id == null) return;
    _done(SupplierDialogSaved(id));
  }

  void _open(Supplier supplier) => _done(SupplierDialogOpenExisting(supplier));

  /// The lookup's verdict, source and time, read as one announcement.
  Widget _reviewHeader(BuildContext context, SupplierPrefill prefill) {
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
          const FormGap(),
        ],
      ),
    );
  }

  /// The postal code and the city: on one line where the form is wide enough for both.
  Widget _postalAndCity(AppLocalizations l10n) {
    final postal = _field(l10n, 'postalCode', l10n.suppliersFieldPostalCode, maxLength: TextLimits.supplierPostalCode);
    final city = _field(l10n, 'city', l10n.suppliersFieldCity, maxLength: TextLimits.supplierCity);
    return LayoutBuilder(
      builder: (context, box) {
        final paired = box.maxWidth >= _SupplierFormMetrics.pairMinWidth;
        // one tree for both, so a field keeps its focus when the window is resized
        return Flex(
          direction: paired ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: paired ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              flex: paired ? _SupplierFormMetrics.postalFlex : 0,
              fit: paired ? FlexFit.tight : FlexFit.loose,
              child: postal,
            ),
            if (paired) const SizedBox(width: AppSpacing.md),
            Flexible(
              flex: paired ? _SupplierFormMetrics.cityFlex : 0,
              fit: paired ? FlexFit.tight : FlexFit.loose,
              child: city,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final prefill = _prefill;
    final media = MediaQuery.of(context);
    // The keyboard when it is up, otherwise the system navigation bar.
    final bottom = media.viewInsets.bottom > 0 ? media.viewInsets.bottom : media.viewPadding.bottom;
    return FormSubmitKeys(
      onSubmit: _submit,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, AppSpacing.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.supplier == null ? l10n.suppliersAdd : l10n.suppliersEdit,
                      style: theme.textTheme.titleMedium,
                    ),
                    const FormGap(),
                    if (widget.lookupWorkspaceId != null) ...[
                      // the shortcut first: it fills most of what follows
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.tonalIcon(
                          key: const ValueKey('supplier-find-details'),
                          onPressed: _lookup,
                          icon: const Icon(Icons.travel_explore_outlined),
                          label: Text(l10n.supplierLookupFind),
                        ),
                      ),
                      const FormGap.small(),
                      Text(
                        l10n.supplierLookupManualHint,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                    if (prefill != null) ...[const FormGap(), _reviewHeader(context, prefill)],
                    FormSection(
                      title: l10n.suppliersSectionCompany,
                      children: [
                        _field(
                          l10n,
                          'name',
                          l10n.suppliersFieldName,
                          maxLength: TextLimits.supplierName,
                          autofocus: prefill == null,
                        ),
                        _field(
                          l10n,
                          'number',
                          l10n.suppliersFieldNumber,
                          helper: l10n.suppliersFieldNumberHelp,
                          maxLength: TextLimits.supplierNumber,
                        ),
                        _field(l10n, 'contact', l10n.suppliersFieldContact, maxLength: TextLimits.supplierContact),
                      ],
                    ),
                    FormSection(
                      title: l10n.suppliersSectionTax,
                      children: [
                        _field(
                          l10n,
                          'taxId',
                          l10n.suppliersFieldTaxId,
                          helper: l10n.suppliersFieldTaxIdHelp,
                          maxLength: TextLimits.supplierTaxIdEntered,
                        ),
                        CheckboxListTile(
                          key: const ValueKey('supplier-group'),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _group,
                          title: Text(l10n.suppliersFieldGroup),
                          onChanged: (v) => _chosen(() => _group = v ?? false),
                        ),
                      ],
                    ),
                    FormSection(
                      title: l10n.suppliersSectionAddress,
                      children: [
                        _field(l10n, 'street', l10n.siteStreet, maxLength: TextLimits.supplierStreet),
                        _postalAndCity(l10n),
                        CountryField(
                          textKey: ValueKey(_widgetKeys['countryCode']!),
                          controller: _fields['countryCode'],
                          label: l10n.suppliersFieldCountry,
                          helper: _helper(l10n, 'countryCode'),
                          error: _step.value.countryError,
                          enabled: !_step.value.busy,
                          list: CountryList.postal, // #4536: a supplier anywhere
                        ),
                        ValueListenableBuilder(
                          valueListenable: _fields['countryCode'],
                          builder: (context, country, _) => AddressRegionField(
                            key: ValueKey('supplier-region-${country.text.trim().toUpperCase()}'),
                            fieldKey: 'supplier-region',
                            country: country.text.trim().toUpperCase(),
                            value: _region,
                            error: _regionError,
                            enabled: !_step.value.busy,
                            onChanged: (v) {
                              TaskSession.maybeOf(context)?.markChanged();
                              _setRegion(v);
                              _onEdited();
                            },
                          ),
                        ),
                      ],
                    ),
                    SupplierSaveStatus(key: _statusKey, state: _step.value, onOpen: _open),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 0, AppSpacing.xl, AppSpacing.lg),
              // Side by side while they fit; stacked when they do not.
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                overflowSpacing: AppSpacing.sm,
                overflowAlignment: OverflowBarAlignment.end,
                overflowDirection: VerticalDirection.up,
                children: [
                  TextButton(
                    key: const ValueKey('supplier-cancel'),
                    // the task asks before typed work is left
                    onPressed: _step.value.busy ? null : () => Navigator.of(context).maybePop(),
                    child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                  ),
                  FilledButton(
                    key: const ValueKey('supplier-save'),
                    onPressed: _step.value.busy ? null : _submit,
                    child: Text(MaterialLocalizations.of(context).saveButtonLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The supplier form's name field: where the name's own error shows.
const _nameField = 'name';
