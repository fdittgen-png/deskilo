// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- the contacts of a supplier and what was agreed with it: each contact with its role, its e-mail and its phone, one of them the
// preferred purchasing contact a new order is addressed to; the currency its orders are placed in, the days its bills are due, the days its
// orders take. A contact is added, changed, retired and brought back; the old contact text of the supplier can be made the first contact.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/moved_values.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/supplier_contact_commands.dart';
import '../../domain/payment_term_profile.dart';
import '../../domain/supplier_contact.dart';
import '../../domain/supplier_saved_values.dart';
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/supplier_contact_providers.dart';
import '../payment_term_profile_names.dart';
import '../supplier_contact_names.dart';
import 'supplier_moved_words.dart';

/// What a refusal says.
String _problemText(AppLocalizations l10n, SupplierContactProblem problem) => switch (problem) {
  SupplierContactProblem.nameTaken => l10n.supplierContactRoleNameTaken,
  SupplierContactProblem.nameRequired => l10n.supplierContactNameRequired,
  SupplierContactProblem.emailInvalid => l10n.supplierContactEmailInvalid,
  SupplierContactProblem.preferredNeedsEmail => l10n.supplierContactPreferredNeedsEmail,
  SupplierContactProblem.termsInvalid => l10n.supplierTermsInvalid,
  SupplierContactProblem.changedMeanwhile => l10n.movedValuesTitle,
  SupplierContactProblem.failed => l10n.supplierContactSaveFailed,
};

/// The field of the contact form that holds each column of text.
const _contactFields = {
  SupplierColumn.name: 'contactName',
  SupplierColumn.email: 'contactEmail',
  SupplierColumn.phone: 'contactPhone',
  SupplierColumn.note: 'contactNote',
};

/// Opens the contacts and the terms of [supplier].
Future<void> showSupplierContactsDialog(BuildContext context, String workspaceId, Supplier supplier) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _SupplierContactsDialog(workspaceId: workspaceId, supplier: supplier),
);

class _SupplierContactsDialog extends ConsumerWidget {
  const _SupplierContactsDialog({required this.workspaceId, required this.supplier});

  final String workspaceId;
  final Supplier supplier;

  SupplierKey get _key => (workspaceId: workspaceId, supplierId: supplier.id);

  Future<void> _done(BuildContext context, WidgetRef ref, SupplierContactProblem? problem) async {
    ref
      ..invalidate(supplierContactsProvider(_key))
      ..invalidate(supplierTermsProvider(_key));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, SupplierContact? contact, List<SupplierContactRole> roles) async {
    final l10n = context.l10n;
    final commands = ref.read(supplierContactCommandsProvider);
    final active = activeSupplierContactRoles(roles);
    final fields = FormControllers({
      'contactName': contact?.name ?? '',
      'contactEmail': contact?.email ?? '',
      'contactPhone': contact?.phone ?? '',
      'contactNote': contact?.note ?? '',
    });
    var roleId = contact?.roleId ?? active.firstOrNull?.id;
    var preferred = contact?.preferred ?? false;
    final names = {for (final r in roles) r.id: supplierContactRoleName(l10n, r)};
    VoidCallback redraw = () {};
    // what the form showed, and of a value somebody else changed what the person was told
    final seen = contact == null ? null : supplierContactValues(supplierContactDraftOf(contact));
    final moved = MovedValues(
      put: (value) {
        final now = value.now;
        switch (value.column) {
          case SupplierColumn.role:
            roleId = now as String?;
          case SupplierColumn.preferred:
            preferred = now == true;
          case final column:
            if (_contactFields[column] case final field?) fields[field].text = now as String? ?? '';
        }
        redraw();
      },
      again: () {},
    );
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: contact == null ? l10n.supplierContactAdd : l10n.supplierContactEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('supplier-contact-save'),
        onDispose: () {
          fields.dispose();
          moved.dispose();
        },
        validate: () => {
          if (fields.text('contactName').trim().isEmpty) 'contactName': l10n.supplierContactNameRequired,
        },
        onSubmit: () async {
          final role = roleId;
          if (role == null) return l10n.supplierContactSaveFailed;
          seen?.addAll(moved.handOver());
          final problem = await commands.saveContact(
            workspaceId,
            SupplierContactDraft(
              id: contact?.id,
              supplierId: supplier.id,
              name: fields.text('contactName'),
              roleId: role,
              email: fields.text('contactEmail'),
              phone: fields.text('contactPhone'),
              note: fields.text('contactNote'),
              preferred: preferred,
              seen: seen,
            ),
            onMoved: moved.refused,
          );
          ref.invalidate(supplierContactsProvider(_key));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) {
          redraw = refresh;
          return [
          MovedValuesScope(
            values: moved,
            words: (value) => supplierMovedWords(context, value, seen: seen ?? const {}, names: names),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          MovedValuePlace(columns: const {SupplierColumn.name}, child: AppTextField(
            key: const ValueKey('supplier-contact-name'),
            controller: fields['contactName'],
            fieldKey: 'contactName',
            label: l10n.supplierContactName,
            autofocus: true,
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.role}, child: AppDropdownField<String>(
            key: const ValueKey('supplier-contact-role'),
            label: l10n.supplierContactRole,
            value: roleId,
            items: [
              for (final r in roles)
                if (!r.retired || r.id == contact?.roleId) (r.id, supplierContactRoleName(l10n, r)),
            ],
            onChanged: (v) {
              roleId = v ?? roleId;
              refresh();
            },
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.email}, child: AppTextField(
            key: const ValueKey('supplier-contact-email'),
            controller: fields['contactEmail'],
            fieldKey: 'contactEmail',
            label: l10n.supplierContactEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.phone}, child: AppTextField(
            key: const ValueKey('supplier-contact-phone'),
            controller: fields['contactPhone'],
            fieldKey: 'contactPhone',
            label: l10n.billingCustomerPhone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
          )),
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.note}, child: AppTextField(key: const ValueKey('supplier-contact-note'), controller: fields['contactNote'], fieldKey: 'contactNote', label: l10n.supplierContactNote)),
          if (!(contact?.retired ?? false))
            MovedValuePlace(columns: const {SupplierColumn.preferred}, child: AppSwitchRow(
              key: const ValueKey('supplier-contact-preferred'),
              title: l10n.supplierContactPreferred,
              value: preferred,
              onChanged: (v) {
                preferred = v;
                refresh();
              },
            )),
              ],
            ),
          ),
        ];
        },
      ),
    );
  }

  /// The contacts of the supplier, what to do with each, how to add one.
  Widget _list(BuildContext context, WidgetRef ref, List<SupplierContact> contacts, List<SupplierContactRole> roles) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (contacts.isEmpty) Text(l10n.supplierContactsNone, key: const ValueKey('supplier-contacts-none')),
        for (final c in contacts) _tile(context, ref, c, roles),
        // the text becomes a contact as it stands: while filming it is invented, and nothing invented is saved
        if (contacts.isEmpty && supplier.contact.trim().isNotEmpty && roles.isNotEmpty && !ref.watch(recordingPrivacyProvider))
          _fromText(context, ref, roles),
        TextButton.icon(
          key: const ValueKey('supplier-contact-add'),
          onPressed: roles.isEmpty ? null : () => _edit(context, ref, null, roles),
          icon: const Icon(Icons.add),
          label: Text(l10n.supplierContactAdd),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, WidgetRef ref, SupplierContact c, List<SupplierContactRole> roles) {
    final l10n = context.l10n;
    final role = roles.where((r) => r.id == c.roleId).map((r) => supplierContactRoleName(l10n, r)).firstOrNull ?? '';
    return ListTile(
      key: ValueKey('supplier-contact-${c.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(c.preferred ? Icons.star : Icons.person_outline),
      title: Text(c.name),
      subtitle: Text([
        role,
        if (c.email.isNotEmpty) c.email,
        if (c.phone.isNotEmpty) c.phone,
        if (c.preferred) l10n.supplierContactPreferredMark,
        if (c.retired) l10n.supplierContactRetiredMark,
      ].where((p) => p.isNotEmpty).join(' · ')),
      // the form would save what the tile shows, which is invented while filming
      onTap: ref.watch(recordingPrivacyProvider) ? null : () => _edit(context, ref, c, roles),
      trailing: TextButton(
        key: ValueKey('supplier-contact-retire-${c.id}'),
        onPressed: () async {
          final problem = await ref.read(supplierContactCommandsProvider).setContactRetired(workspaceId, c.id, retired: !c.retired);
          if (context.mounted) await _done(context, ref, problem);
        },
        child: Text(c.retired ? l10n.supplierContactRestore : l10n.supplierContactRetire),
      ),
    );
  }

  /// The old contact text of the supplier, made its first contact.
  Widget _fromText(BuildContext context, WidgetRef ref, List<SupplierContactRole> roles) {
    return TextButton(
      key: const ValueKey('supplier-contact-from-text'),
      onPressed: () async {
        final role = roles.where((r) => r.code == BuiltInContactRole.other).firstOrNull ?? activeSupplierContactRoles(roles).first;
        final text = supplier.contact.trim();
        final problem = await ref.read(supplierContactCommandsProvider).saveContact(
          workspaceId,
          SupplierContactDraft(supplierId: supplier.id, name: text.length > 120 ? text.substring(0, 120) : text, roleId: role.id, email: '', note: text),
        );
        if (context.mounted) await _done(context, ref, problem);
      },
      child: Text(context.l10n.supplierContactFromText),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(supplierContactCommandsProvider);
    final roles = ref.watch(supplierContactRolesProvider(workspaceId)).value ?? const <SupplierContactRole>[]; // empty-ok: the roles only name a contact; none leaves a contact unnamed
    // #4522 -- the profiles a supplier may name, where the business keeps them
    final profilesOn = ref.watch(paymentTermProfilesOnProvider);
    final profiles = profilesOn ? activePaymentTermProfiles(ref.watch(paymentTermProfilesProvider(workspaceId)).value ?? const []) : const <PaymentTermProfile>[]; // empty-ok: no profile offers the days alone
    return TaskChoice(
      key: const ValueKey('supplier-contacts-dialog'),
      title: l10n.supplierContactsTitle(supplier.name),
      help: HelpDot(l10n.suppliersContacts, anchor: MoneyHelpAnchor.moneySupplierContacts),
      content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AsyncReadBody<List<SupplierContact>>.part(
                value: ref.watch(supplierContactsProvider(_key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
                onRetry: () => ref.invalidate(supplierContactsProvider(_key)),
                data: (contacts) => _list(context, ref, contacts, roles),
              ),
              const FormGap.large(),
              Text(l10n.supplierTermsTitle, style: Theme.of(context).textTheme.titleSmall),
              const FormGap.small(),
              AsyncReadBody<SupplierTerms>.part(
                value: ref.watch(supplierTermsProvider(_key)),
                onRetry: () => ref.invalidate(supplierTermsProvider(_key)),
                data: (terms) => _Terms(key: ValueKey('supplier-terms-${supplier.id}'), terms: terms, profiles: profiles, onSave: (t, seen, onMoved) async {
                  final problem = await commands.saveTerms(workspaceId, supplier.id, t, seen: seen, onMoved: onMoved);
                  // the saved terms are no typed work to lose: the task closes without asking
                  if (problem == null && context.mounted) TaskSession.maybeOf(context)?.completed();
                  // the notes under the fields say it where somebody else changed a term
                  if (context.mounted) await _done(context, ref, problem == SupplierContactProblem.changedMeanwhile ? null : problem);
                }),
              ),
            ],
          ),
      actions: [TextButton(key: const ValueKey('supplier-contacts-close'), onPressed: () => Navigator.of(context).maybePop(), child: Text(MaterialLocalizations.of(context).closeButtonLabel))],
    );
  }
}

/// The terms of a supplier: each filled in or left empty.
class _Terms extends StatefulWidget {
  const _Terms({super.key, required this.terms, required this.onSave, this.profiles = const []});

  final SupplierTerms terms;

  /// The active profiles the supplier may name; none: the picker is not shown.
  final List<PaymentTermProfile> profiles;

  /// Saves the terms of a form that showed the second; the third hears the values somebody else changed since.
  final Future<void> Function(SupplierTerms terms, Map<String, Object?> seen, OnMoved onMoved) onSave;

  @override
  State<_Terms> createState() => _TermsState();
}

class _TermsState extends State<_Terms> {
  late final _currency = TextEditingController(text: widget.terms.orderCurrency ?? '');
  late final _term = TextEditingController(text: widget.terms.paymentTermDays?.toString() ?? '');
  late final _lead = TextEditingController(text: widget.terms.orderLeadDays?.toString() ?? '');
  late String? _profile = widget.terms.paymentTermProfileId;

  /// What the form showed of each term, and of one somebody else changed what the person was told.
  late final Map<String, Object?> _seen = supplierTermValues(widget.terms);

  /// The terms somebody else changed meanwhile. A decision about them is saved with the next press of Save.
  late final MovedValues _moved = MovedValues(put: (value) => setState(() => _put(value.column, value.now)), again: () {});

  /// Puts what is stored in [column] into its field.
  void _put(String column, Object? stored) {
    switch (column) {
      case SupplierColumn.orderCurrency:
        _currency.text = '${stored ?? ''}';
      case SupplierColumn.termDays:
        _term.text = '${stored ?? ''}';
      case SupplierColumn.leadDays:
        _lead.text = '${stored ?? ''}';
      case SupplierColumn.termProfile:
        _profile = stored as String?;
    }
  }

  /// The terms were read again: a field nobody touched shows what is stored now, one that was typed in keeps its text.
  @override
  void didUpdateWidget(_Terms old) {
    super.didUpdateWidget(old);
    final typed = supplierTermValues(_entered());
    for (final MapEntry(key: column, value: now) in supplierTermValues(widget.terms).entries) {
      final untouched = typed[column] == _seen[column];
      if (untouched && typed[column] != now) _put(column, now);
      if (untouched || typed[column] == now) _seen[column] = now;
    }
  }

  /// The terms as entered.
  SupplierTerms _entered() => SupplierTerms(
    orderCurrency: _currency.text.trim().isEmpty ? null : _currency.text.trim().toUpperCase(),
    paymentTermDays: _days(_term),
    orderLeadDays: _days(_lead),
    paymentTermProfileId: _profile,
  );

  /// Saves what is entered over what was seen.
  Future<void> _save() {
    _seen.addAll(_moved.handOver());
    return widget.onSave(_entered(), Map.of(_seen), _moved.refused);
  }

  @override
  void dispose() {
    _moved.dispose();
    _currency.dispose();
    _term.dispose();
    _lead.dispose();
    super.dispose();
  }

  int? _days(TextEditingController c) => int.tryParse(c.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final names = {for (final p in widget.profiles) p.id: paymentTermProfileName(l10n, p)};
    return MovedValuesScope(values: _moved, words: (value) => supplierMovedWords(context, value, seen: _seen, names: names), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MovedValuePlace(
          columns: const {SupplierColumn.orderCurrency},
          child: CurrencyField(textKey: const ValueKey('supplier-terms-currency'), controller: _currency, label: l10n.supplierTermsCurrency),
        ),
        if (widget.profiles.isNotEmpty) ...[
          const FormGap(),
          MovedValuePlace(columns: const {SupplierColumn.termProfile}, child: AppDropdownField<String?>(
            key: const ValueKey('supplier-terms-profile'),
            label: l10n.paymentTermProfileField,
            value: widget.profiles.any((p) => p.id == _profile) ? _profile : null,
            items: [(null, l10n.paymentTermProfileNone), for (final p in widget.profiles) (p.id, paymentTermProfileName(l10n, p))],
            onChanged: (v) => setState(() => _profile = v),
          )),
        ],
        const FormGap(),
        MovedValuePlace(columns: const {SupplierColumn.termDays}, child: AppTextField(
          key: const ValueKey('supplier-terms-payment-days'),
          controller: _term,
          label: l10n.supplierTermsPaymentDays,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
        )),
        const FormGap(),
        MovedValuePlace(columns: const {SupplierColumn.leadDays}, child: AppTextField(
          key: const ValueKey('supplier-terms-lead-days'),
          controller: _lead,
          label: l10n.supplierTermsLeadDays,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
        )),
        const FormGap(),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            key: const ValueKey('supplier-terms-save'),
            onPressed: _save,
            child: Text(MaterialLocalizations.of(context).saveButtonLabel),
          ),
        ),
      ],
    ));
  }
}
