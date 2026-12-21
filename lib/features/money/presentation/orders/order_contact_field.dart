// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person an order names to talk to at its customer: one of the persons the
// server suggests for that customer (its contacts, the preferred one first,
// then the persons on the published card of the business the customer is), a
// person typed by hand, or nobody. A person typed who is not among the
// customer's contacts can be kept as one with "Save as contact", which then
// names the contact saved. The order keeps a copy of the person: the server
// takes a contact's own name, e-mail and phone when the draft is saved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/customer_contact_commands.dart';
import '../../domain/customer_contact.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_contact_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/customer_contacts_section.dart' show customerContactProblemText;

/// The choice that names nobody.
const _none = 'none';

/// The choice that lets the issuer type the person.
const _typed = 'typed';

/// The choice of the [index]th suggestion from a published card, which has no id of its own.
String _card(int index) => 'card-$index';

/// The contact picker of the order being edited, and the fields of a person typed. Nothing is shown before the order
/// has a customer: the suggestions are that customer's.
class OrderContactInput extends ConsumerStatefulWidget {
  const OrderContactInput({
    required this.workspaceId,
    required this.subjectId,
    required this.header,
    required this.onChanged,
    required this.locked,
    super.key,
  });

  final String workspaceId;

  /// The order's customer; null before one is chosen.
  final String? subjectId;
  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;

  /// While a save runs nothing changes.
  final bool locked;

  @override
  ConsumerState<OrderContactInput> createState() => _OrderContactInputState();
}

class _OrderContactInputState extends ConsumerState<OrderContactInput> {
  late final _name = TextEditingController(text: _typedOf(widget.header)?.name ?? '');
  late final _email = TextEditingController(text: _typedOf(widget.header)?.email ?? '');
  late final _phone = TextEditingController(text: _typedOf(widget.header)?.phone ?? '');

  /// Whether the issuer chose to type the person, also while the name is still empty.
  late bool _typing = _typedOf(widget.header) != null;
  bool _saving = false;

  /// The person [header] names when it was typed (no contact id); null otherwise.
  static OrderContact? _typedOf(CustomerOrderHeader header) => switch (header.contact) {
    final contact? when contact.contactId == null => contact,
    _ => null,
  };

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// The person typed, as the order's copy; null while no name is typed, which names nobody.
  OrderContact? get _typedContact => _name.text.trim().isEmpty
      ? null
      : OrderContact(name: _name.text.trim(), email: _email.text.trim(), phone: _phone.text.trim());

  /// The choice [contact] is among [suggestions]: a contact by its id, a card's person by its name, else typed.
  String _choiceOf(OrderContact? contact, List<OrderContactSuggestion> suggestions) {
    if (contact == null) return _typing ? _typed : _none;
    if (contact.contactId case final id?) return id;
    if (_typing) return _typed;
    for (final (i, s) in suggestions.indexed) {
      if (s.source == OrderContactSource.card && s.name == contact.name && contact.email.isEmpty) return _card(i);
    }
    return _typed;
  }

  /// Shows or hides the fields of a person typed.
  void _setTyping(bool typing) => setState(() => _typing = typing);

  /// Hands the header on with the person the choice [value] names.
  void _choose(String value, List<OrderContactSuggestion> suggestions) {
    final header = widget.header;
    if (value == _none) {
      _setTyping(false);
      widget.onChanged(header.withContact(null));
      return;
    }
    if (value == _typed) {
      // the person named so far is the start of what is typed
      final current = header.contact;
      _name.text = current?.name ?? '';
      _email.text = current?.email ?? '';
      _phone.text = current?.phone ?? '';
      _setTyping(true);
      widget.onChanged(header.withContact(_typedContact));
      return;
    }
    final chosen = [
      for (final (i, s) in suggestions.indexed)
        if (s.contactId == value || _card(i) == value) s,
    ].firstOrNull; // empty-ok: a choice no longer suggested leaves the order as it was
    if (chosen == null) return;
    _setTyping(false);
    widget.onChanged(header.withContact(chosen.toOrderContact()));
  }

  /// Keeps the person typed as a contact of the customer, and names that contact on the order.
  Future<void> _saveAsContact(String subjectId, OrderContact typed) async {
    final l10n = context.l10n;
    setState(() => _saving = true);
    final outcome = await ref
        .read(customerContactCommandsProvider)
        .save(
          widget.workspaceId,
          CustomerContactDraft(subjectId: subjectId, name: typed.name, email: typed.email, phone: typed.phone),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    final saved = outcome.saved;
    if (saved == null) {
      AppSnack.error(context, customerContactProblemText(l10n, outcome.problem ?? CustomerContactProblem.failed));
      return;
    }
    ref
      ..invalidate(orderContactSuggestionsProvider((workspaceId: widget.workspaceId, subjectId: subjectId)))
      ..invalidate(customerContactsProvider((workspaceId: widget.workspaceId, subjectId: subjectId)));
    _setTyping(false);
    widget.onChanged(
      widget.header.withContact(
        OrderContact(contactId: saved.id, name: saved.name, email: saved.email, phone: saved.phone),
      ),
    );
    AppSnack.info(context, l10n.orderContactSavedAs(saved.name));
  }

  /// The label of suggestion [s] in the picker: a contact with what it does, a card's person said so.
  static String _label(AppLocalizations l10n, OrderContactSuggestion s) => switch (s.source) {
    OrderContactSource.card => l10n.orderContactFromCard(s.name),
    OrderContactSource.contact => [s.name, s.function].where((p) => p.trim().isNotEmpty).join(' · '),
  };

  @override
  Widget build(BuildContext context) {
    final subjectId = widget.subjectId;
    if (subjectId == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final suggestions =
        ref.watch(orderContactSuggestionsProvider((workspaceId: widget.workspaceId, subjectId: subjectId))).value ??
        const <OrderContactSuggestion>[]; // empty-ok: no suggestion read yet leaves "nobody" and "another person"
    final contact = widget.header.contact;
    final value = _choiceOf(contact, suggestions);
    final items = [
      (_none, l10n.visibilityNobody),
      for (final (i, s) in suggestions.indexed) (s.contactId ?? _card(i), _label(l10n, s)),
      // a contact the order names that is no longer suggested (retired since) stays shown as the order names it
      if (contact?.contactId case final id? when !suggestions.any((s) => s.contactId == id)) (id, contact!.name),
      (_typed, l10n.orderContactTyped),
    ];
    final typed = _typedContact;
    // "Save as contact" only for a person who is not one of the customer's contacts yet, by whoever keeps them
    final canSave = value == _typed &&
        typed != null &&
        MoneyViewData.mayManageBillingCustomers(ref) &&
        !suggestions.any(
          (s) => s.source == OrderContactSource.contact && s.name.trim().toLowerCase() == typed.name.toLowerCase(),
        );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          AppDropdownField<String>(
            key: const ValueKey('order-contact'),
            label: l10n.orderContactField,
            value: value,
            items: items,
            itemKey: (v) => ValueKey('order-contact-$v'),
            helper: l10n.orderContactHelper,
            onChanged: widget.locked
                ? null
                : (v) {
                    if (v != null && v != value) _choose(v, suggestions);
                  },
          ),
          if (value == _typed) ...[
            AppTextField(
              key: const ValueKey('order-contact-name'),
              controller: _name,
              label: l10n.orderContactName,
              enabled: !widget.locked,
              onChanged: (_) => widget.onChanged(widget.header.withContact(_typedContact)),
            ),
            AppTextField(
              key: const ValueKey('order-contact-email'),
              controller: _email,
              label: l10n.orderContactEmail,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              enabled: !widget.locked,
              onChanged: (_) => widget.onChanged(widget.header.withContact(_typedContact)),
            ),
            AppTextField(
              key: const ValueKey('order-contact-phone'),
              controller: _phone,
              label: l10n.orderContactPhone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              enabled: !widget.locked,
              onChanged: (_) => widget.onChanged(widget.header.withContact(_typedContact)),
            ),
            if (canSave)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('order-contact-save-as'),
                  onPressed: _saving || widget.locked ? null : () => _saveAsContact(subjectId, typed),
                  icon: const Icon(Icons.person_add_alt_outlined),
                  label: Text(l10n.orderContactSaveAs),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
