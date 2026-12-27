// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The supplier form: a task (a sheet on a phone, a dialog on a tablet, a
// panel beside the suppliers at the desk) with the part every business is
// entered in (core's party_fields.dart), what only a supplier has below it,
// and the save step (supplier_save_step.dart), which saves while the form is
// open.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/people/already_here.dart';
import '../../../../core/people/same_person.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/party_fields.dart';
import '../../../../core/ui/postal_address_fields.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_link.dart' show NewLinkedRecord;
import 'new_from_code.dart';
import 'party_lookup.dart';
import 'supplier_form_parts.dart';
import 'supplier_here_already.dart';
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

/// A supplier made from the code of a business, with its link asked.
class SupplierDialogLinked extends SupplierDialogResult {
  const SupplierDialogLinked(this.record);

  final NewLinkedRecord record;
}

/// Somebody who is here in another role was taken: the form goes on for that person, with [start], what was typed.
class SupplierDialogForPerson extends SupplierDialogResult {
  const SupplierDialogForPerson(this.person, this.start);

  final PersonHit person;
  final SupplierStart start;
}

/// Asks for a supplier's master data and saves it with [onSave] (the id
/// saved, or null when nothing was sent); null when cancelled. [business] is
/// the person's own: a new supplier starts in its `country`, and with
/// `lookupWorkspaceId` the form offers Find by VAT number, which fills the
/// fields from a registry for review. [compared] is what the duplicate checks
/// read and how a message names one of them. A new supplier is compared with who is here in the workspace [askIn]; without
/// it the form does not ask. With a [business] that can ask by code, a new supplier can be made from the
/// code of its business.
Future<SupplierDialogResult?> showSupplierDialog(
  BuildContext context,
  Supplier? supplier, {
  required Future<String?> Function(SupplierDraft draft) onSave,
  required TaxReferenceSet reference,
  required ({String country, String? lookupWorkspaceId, AskByCode? byCode}) business,
  SuppliersCompared compared = (existing: const [], labelOf: supplierOwnLabel),
  String? askIn,
}) => showTask<SupplierDialogResult>(
  context,
  size: TaskSize.standard,
  builder: (_) => _SupplierDialog(
    supplier: supplier,
    here: supplier == null && askIn != null ? (workspaceId: askIn, personId: null) : null,
    onSave: onSave,
    homeCountry: business.country,
    lookupWorkspaceId: business.lookupWorkspaceId,
    existing: compared.existing,
    labelOf: compared.labelOf,
    reference: reference,
    fromCode: business.byCode,
  ),
);

/// Opens the form of a new supplier filled in with [start], for a person the business knows already. It asks who is here in
/// [here], and does not name the person it was opened for.
Future<SupplierDialogResult?> showSupplierDialogFor(
  BuildContext context,
  SupplierStart? start, {
  required Future<String?> Function(SupplierDraft draft) onSave,
  required TaxReferenceSet reference,
  required ({String country, String? lookupWorkspaceId, AskByCode? byCode}) business,
  required SuppliersCompared compared,
  required SupplierAsksIn here,
}) => showTask<SupplierDialogResult>(
  context,
  size: TaskSize.standard,
  builder: (_) => _SupplierDialog(
    supplier: null,
    start: start,
    here: here,
    onSave: onSave,
    homeCountry: business.country,
    lookupWorkspaceId: business.lookupWorkspaceId,
    existing: compared.existing,
    labelOf: compared.labelOf,
    reference: reference,
    fromCode: business.byCode,
  ),
);

/// What the form of a new supplier opens with when the business knows them already: the party and how to reach them.
typedef SupplierStart = ({PartyValues party, String contact});

/// The widget keys of the part every business is entered in, as the recorder and the tests drive them here.
const PartyKeys _partyKeys = (
  vat: 'supplier-tax-id',
  name: 'supplier-name',
  address: (
    street: 'supplier-street',
    postalCode: 'supplier-postal',
    city: 'supplier-city',
    country: 'supplier-country',
    region: 'supplier-region',
  ),
);

/// What the server takes of each shared field.
const _limits = {
  PartyFields.vat: TextLimits.supplierTaxIdEntered,
  PartyFields.name: TextLimits.supplierName,
  PostalAddressFields.street: TextLimits.supplierStreet,
  PostalAddressFields.postalCode: TextLimits.supplierPostalCode,
  PostalAddressFields.city: TextLimits.supplierCity,
};

class _SupplierDialog extends StatefulWidget {
  const _SupplierDialog({
    required this.supplier,
    required this.onSave,
    required this.homeCountry,
    required this.lookupWorkspaceId,
    required this.existing,
    required this.labelOf,
    required this.reference,
    this.fromCode,
    this.start,
    this.here,
  });

  /// Where the form asks who is here already; null for one that does not ask.
  final SupplierAsksIn? here;

  /// What a new supplier starts with; null for one nothing is known of.
  final SupplierStart? start;

  final AskByCode? fromCode;
  final Supplier? supplier;
  final Future<String?> Function(SupplierDraft draft) onSave;
  final String homeCountry;
  final String? lookupWorkspaceId;
  final List<Supplier> existing;
  final SupplierLabel labelOf;
  final TaxReferenceSet reference;

  @override
  State<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends State<_SupplierDialog> {
  /// The supplier as it was read; null for a new one.
  late final Supplier? _read = widget.supplier;

  /// The code that takes the place of the other fields; null while a supplier is edited.
  late final NewFromCode? _code = switch (widget.fromCode) {
    final ask? when _read == null => NewFromCode(ask),
    _ => null,
  };

  /// Whether the business of the typed code is being asked.
  bool _asking = false;

  /// The business the form opened with.
  late final PartyValues _start = switch (_read) {
    null => widget.start?.party ?? PartyValues.startingIn(widget.homeCountry),
    final s => PartyValues(
      name: s.name,
      vatId: s.taxIdEntered,
      address: (
        street: s.street,
        postalCode: s.postalCode,
        city: s.city,
        country: s.countryCode,
        subdivision: s.subdivision,
      ),
    ),
  };
  late final FormControllers _fields = FormControllers({
    ...PartyFields.texts(_start),
    _number: _read?.number ?? '',
    _contact: _read?.contact ?? widget.start?.contact ?? '',
  });
  late bool _group = _read?.taxIdKind == SupplierIdKind.vatGroup;

  /// The part every business is entered in.
  late final PartyFields _party = PartyFields(_fields, keys: _partyKeys, start: _start);

  /// What the registry filled in.
  late final PartyLookup _lookup = PartyLookup(_party);

  /// What the save step says, and whether it is under way.
  late final SupplierSaveStep _step = SupplierSaveStep(
    existing: widget.existing,
    labelOf: widget.labelOf,
    onSave: widget.onSave,
    reference: widget.reference,
  );

  /// Who is here already with what is typed; null when the form does not ask.
  AlreadyHere? _here;

  /// Where the save step's words are, scrolled into view when they change.
  final _statusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    for (final key in _fields.values.keys) {
      _fields[key].addListener(_onEdited);
    }
    _step.addListener(_redraw);
    if (widget.here case final here?) {
      _here = AlreadyHere.within(
        ProviderScope.containerOf(context, listen: false),
        workspaceId: here.workspaceId,
        about: here.personId,
        facts: () => supplierFacts(_party.read(), _fields.text(_contact)),
        take: _take,
      );
    }
  }

  /// Goes on with [hit]: a supplier is opened, a person gets this form for themselves, unless they were chosen already.
  VoidCallback? _take(PersonHit hit) {
    if (hit.kind == PersonHitKind.supplier) {
      final supplier = widget.existing.where((s) => s.id == hit.id).firstOrNull;
      return supplier == null ? null : () => _open(supplier);
    }
    if (widget.here?.personId != null || !maySupplyToo(hit)) return null;
    return () => _done(SupplierDialogForPerson(hit, (party: _party.read(), contact: _fields.text(_contact))));
  }

  void _redraw() => setState(() {});

  @override
  void dispose() {
    _fields.dispose();
    _code?.dispose();
    _here?.dispose();
    _step.dispose();
    super.dispose();
  }

  /// An edit: the save step's words follow what the form now holds.
  void _onEdited() => _step.edited(_draft());

  /// The supplier as entered.
  SupplierDraft _draft() {
    final party = _party.read();
    return SupplierDraft(
      id: _read?.id,
      name: party.name,
      number: _fields.text(_number),
      taxId: party.vatId,
      taxIdKind: _group ? SupplierIdKind.vatGroup : SupplierIdKind.vat,
      street: party.address.street,
      postalCode: party.address.postalCode,
      city: party.address.city,
      countryCode: party.address.country,
      subdivision: party.address.subdivision,
      contact: _fields.text(_contact),
    );
  }

  /// A choice or an answer changed the form without a key being typed: still work a way out asks about.
  void _changed() {
    TaskSession.maybeOf(context)?.markChanged();
    _redraw();
    _onEdited();
  }

  /// Asks the registry; a supplier that already carries the number is opened instead.
  Future<void> _find(BuildContext context, String workspaceId) async {
    final existing = await _lookup.ask(
      context,
      workspaceId: workspaceId,
      existing: widget.existing,
      labelOf: widget.labelOf,
      redraw: _changed,
    );
    if (mounted && existing != null) _open(existing);
  }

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

  /// Closes the task with [result]; what was typed is not asked about, the person chose this way out.
  void _done(SupplierDialogResult result) {
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(result);
  }

  Future<void> _submit() async {
    // Save answers under the fields: the keyboard and a field's open list of choices give way to it
    FocusManager.instance.primaryFocus?.unfocus();
    if (_code case final code? when code.typed) return _askByCode(code);
    final refused = _party.problems(context.l10n);
    if (refused.isNotEmpty) {
      _redraw();
      _announce(refused.values.first);
      return;
    }
    final id = await _step.submit(
      _draft(),
      context.l10n,
      announce: _announce,
    );
    if (id == null) return;
    // the save does not wait for it, and stands whatever comes of it
    unawaited(_here?.saved(PersonHitKind.supplier, id));
    if (!mounted) return;
    _done(SupplierDialogSaved(id));
  }

  /// Makes the supplier of the typed code and closes with it, or says under the field why nothing was made.
  Future<void> _askByCode(NewFromCode code) async {
    if (_asking) return;
    setState(() => _asking = true);
    final record = await code.ask(context.l10n);
    if (!mounted) return;
    if (record != null) return _done(SupplierDialogLinked(record));
    setState(() => _asking = false);
    _announce(code.problems.values.first);
  }

  void _open(Supplier supplier) => _done(SupplierDialogOpenExisting(supplier));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = _step.value;
    final workspaceId = widget.lookupWorkspaceId;
    return SupplierFormFrame(
      title: _read == null ? l10n.suppliersAdd : l10n.suppliersEdit,
      busy: state.busy || _asking,
      onSubmit: _submit,
      submitLabel: _code?.typed ?? false ? l10n.newFromCodeAsk : null,
      children: [
        ...?_code?.widgets(l10n, _redraw, enabled: !state.busy && !_asking, showProblem: true),
        // a business that is on DesKilo states the rest itself; what was typed stays for when the code is taken out
        if (!(_code?.typed ?? false)) ..._byHand(l10n, state, workspaceId),
      ],
    );
  }

  /// Everything a supplier typed by hand has.
  List<Widget> _byHand(AppLocalizations l10n, SupplierSaveState state, String? workspaceId) => [
        ..._party.widgets(
          l10n,
          _changed,
          extras: FieldExtras(
            enabled: !state.busy,
            errors: {PartyFields.name: ?state.nameError, PostalAddressFields.country: ?state.countryError},
            helper: (key) => _lookup.helper(l10n, key),
            limits: _limits,
          ),
          slots: PartySlots(
            belowVat: workspaceId == null && _here == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (workspaceId != null)
                        PartyFindButton(
                          buttonKey: const ValueKey('supplier-find-details'),
                          onPressed: state.busy ? null : (context) => _find(context, workspaceId),
                        ),
                      if (_here case final here?) AlreadyHereLines(here, reasons: const {'vat_id'}),
                    ],
                  ),
            review: _lookup.review,
            contact: [
              AppTextField(
                key: const ValueKey('supplier-contact'),
                controller: _fields[_contact],
                label: l10n.suppliersFieldContact,
                enabled: !state.busy,
                maxLength: TextLimits.supplierContact,
              ),
              if (_here case final here?)
                AlreadyHereLines(here, reasons: const {'email', 'phone', 'name', 'name_postal_code', 'legal_id'}),
            ],
          ),
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('supplier-number'),
          controller: _fields[_number],
          label: l10n.suppliersFieldNumber,
          helper: l10n.suppliersFieldNumberHelp,
          enabled: !state.busy,
          maxLength: TextLimits.supplierNumber,
        ),
        const FormGap.small(),
        AppCheckbox(
          key: const ValueKey('supplier-group'),
          value: _group,
          title: l10n.suppliersFieldGroup,
          onChanged: (v) => setState(() => _group = v),
        ),
        SupplierSaveStatus(key: _statusKey, state: state, onOpen: _open, labelOf: widget.labelOf),
      ];
}

/// The controllers of what only a supplier's form holds.
const _number = 'number';
const _contact = 'contact';
