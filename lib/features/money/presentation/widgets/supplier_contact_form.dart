// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one contact of a supplier: a new one, or one that is changed value by value.
import 'package:flutter/material.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/moved_values.dart';
import '../../domain/supplier_contact.dart';
import '../../domain/supplier_saved_values.dart';
import '../supplier_contact_names.dart';
import 'supplier_moved_words.dart';

/// The field that holds each column of text.
const _textFields = {
  SupplierColumn.name: 'contactName',
  SupplierColumn.email: 'contactEmail',
  SupplierColumn.phone: 'contactPhone',
  SupplierColumn.note: 'contactNote',
};

/// What the form of a contact holds: the fields, the choices, what it showed and what somebody else changed meanwhile.
class SupplierContactForm {
  SupplierContactForm(this._contact, {required this.supplierId, required List<SupplierContactRole> roles})
    : _roles = roles,
      _roleId = _contact?.roleId ?? activeSupplierContactRoles(roles).firstOrNull?.id,
      _preferred = _contact?.preferred ?? false,
      _seen = _contact == null ? null : supplierContactValues(supplierContactDraftOf(_contact));

  final SupplierContact? _contact;
  final String supplierId;
  final List<SupplierContactRole> _roles;
  String? _roleId;
  bool _preferred;

  /// What the form showed, and of a value somebody else changed what the person was told; null for a new contact.
  final Map<String, Object?>? _seen;

  late final _fields = FormControllers({
    'contactName': _contact?.name ?? '',
    'contactEmail': _contact?.email ?? '',
    'contactPhone': _contact?.phone ?? '',
    'contactNote': _contact?.note ?? '',
  });

  /// Draws the form again.
  VoidCallback _redraw = () {};

  /// The values somebody else changed meanwhile. A decision about them is saved with the next press of Save.
  late final MovedValues moved = MovedValues(put: _put, again: () {});

  /// Puts the stored [value] into its field.
  void _put(MovedValue value) {
    final now = value.now;
    switch (value.column) {
      case SupplierColumn.role:
        _roleId = now as String?;
      case SupplierColumn.preferred:
        _preferred = now == true;
      case final column:
        if (_textFields[column] case final field?) _fields[field].text = now as String? ?? '';
    }
    _redraw();
  }

  /// Whether the form has a name.
  bool get named => _fields.text('contactName').trim().isNotEmpty;

  /// The contact as entered, over what was seen; null while it has no role.
  SupplierContactDraft? draft() {
    _seen?.addAll(moved.handOver());
    final role = _roleId;
    if (role == null) return null;
    return SupplierContactDraft(
      id: _contact?.id,
      supplierId: supplierId,
      name: _fields.text('contactName'),
      roleId: role,
      email: _fields.text('contactEmail'),
      phone: _fields.text('contactPhone'),
      note: _fields.text('contactNote'),
      preferred: _preferred,
      seen: _seen,
    );
  }

  /// Lets go of the fields.
  void dispose() {
    _fields.dispose();
    moved.dispose();
  }
}

/// The fields of [form], each with the note about it when somebody else changed it; [refresh] draws the sheet again.
class SupplierContactFields extends StatelessWidget {
  const SupplierContactFields({super.key, required this.form, required this.refresh});

  final SupplierContactForm form;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    form._redraw = refresh;
    final names = {for (final r in form._roles) r.id: supplierContactRoleName(l10n, r)};
    return MovedValuesScope(
      values: form.moved,
      words: (value) => supplierMovedWords(context, value, seen: form._seen ?? const {}, names: names),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MovedValuePlace(columns: const {SupplierColumn.name}, child: AppTextField(
            key: const ValueKey('supplier-contact-name'),
            controller: form._fields['contactName'],
            fieldKey: 'contactName',
            label: l10n.supplierContactName,
            autofocus: true,
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.role}, child: AppDropdownField<String>(
            key: const ValueKey('supplier-contact-role'),
            label: l10n.supplierContactRole,
            value: form._roleId,
            items: [
              for (final r in form._roles)
                if (!r.retired || r.id == form._contact?.roleId) (r.id, supplierContactRoleName(l10n, r)),
            ],
            onChanged: (v) {
              form._roleId = v ?? form._roleId;
              refresh();
            },
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.email}, child: AppTextField(
            key: const ValueKey('supplier-contact-email'),
            controller: form._fields['contactEmail'],
            fieldKey: 'contactEmail',
            label: l10n.supplierContactEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.phone}, child: AppTextField(
            key: const ValueKey('supplier-contact-phone'),
            controller: form._fields['contactPhone'],
            fieldKey: 'contactPhone',
            label: l10n.billingCustomerPhone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.note}, child: AppTextField(key: const ValueKey('supplier-contact-note'), controller: form._fields['contactNote'], fieldKey: 'contactNote', label: l10n.supplierContactNote)),
          if (!(form._contact?.retired ?? false))
            MovedValuePlace(columns: const {SupplierColumn.preferred}, child: AppSwitchRow(
              key: const ValueKey('supplier-contact-preferred'),
              title: l10n.supplierContactPreferred,
              value: form._preferred,
              onChanged: (v) {
                form._preferred = v;
                refresh();
              },
            )),
        ],
      ),
    );
  }
}
