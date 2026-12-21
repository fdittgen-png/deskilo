// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The persons the business knows at one customer, in the customer's record:
// each with its function, e-mail and phone, the preferred one marked, a
// retired one said so. Whoever manages the customers adds one, changes one,
// retires one (kept, still on the orders that name it, no longer suggested),
// brings it back or erases it (its data gone; an order keeps its own copy).
// The record shows it while sales orders are on: only an order names a contact.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/customer_contact_commands.dart';
import '../../domain/customer_contact.dart';
import '../../providers/customer_contact_providers.dart';

/// What a refusal of a contact says.
String customerContactProblemText(AppLocalizations l10n, CustomerContactProblem problem) => switch (problem) {
  CustomerContactProblem.nameRequired => l10n.customerContactNameRequired,
  CustomerContactProblem.emailInvalid => l10n.customerContactEmailInvalid,
  CustomerContactProblem.tooLong => l10n.customerContactTooLong,
  CustomerContactProblem.stale => l10n.customerContactStale,
  CustomerContactProblem.failed => l10n.customerContactSaveFailed,
};

/// Asks whether the contact [name] is to be erased; true only when the person confirms.
Future<bool> askCustomerContactErase(BuildContext context, String name) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.customerContactErase),
      content: Text(l10n.customerContactEraseAsk(name)),
      actions: [
        TextButton(
          key: const ValueKey('customer-contact-erase-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('customer-contact-erase-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.customerContactErase),
        ),
      ],
    ),
  );
  return sure ?? false;
}

/// The contacts of the customer [subjectId] of [workspaceId]; with [canManage] the doors to add, change, retire and
/// erase them.
class CustomerContactsSection extends ConsumerWidget {
  const CustomerContactsSection({
    required this.workspaceId,
    required this.subjectId,
    required this.canManage,
    super.key,
  });

  final String workspaceId;
  final String subjectId;
  final bool canManage;

  CustomerKey get _key => (workspaceId: workspaceId, subjectId: subjectId);

  /// Reads the contacts again, and says [problem] when a change was refused.
  void _done(BuildContext context, WidgetRef ref, CustomerContactProblem? problem) {
    ref.invalidate(customerContactsProvider(_key));
    if (problem != null && context.mounted) AppSnack.error(context, customerContactProblemText(context.l10n, problem));
  }

  /// Opens the editor of [contact], or of a new contact of the customer.
  Future<void> _edit(BuildContext context, WidgetRef ref, CustomerContact? contact) async {
    final l10n = context.l10n;
    final commands = ref.read(customerContactCommandsProvider);
    final fields = FormControllers({
      'contactName': contact?.name ?? '',
      'contactFunction': contact?.function ?? '',
      'contactEmail': contact?.email ?? '',
      'contactPhone': contact?.phone ?? '',
      'contactNote': contact?.note ?? '',
    });
    var preferred = contact?.preferred ?? false;
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: contact == null ? l10n.customerContactAdd : l10n.customerContactEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('customer-contact-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('contactName').trim().isEmpty) 'contactName': l10n.customerContactNameRequired,
        },
        onSubmit: () async {
          final outcome = await commands.save(
            workspaceId,
            CustomerContactDraft(
              id: contact?.id,
              subjectId: subjectId,
              // a change is sent at the revision read, so one made meanwhile is not overwritten
              revision: contact?.revision,
              name: fields.text('contactName'),
              function: fields.text('contactFunction'),
              email: fields.text('contactEmail'),
              phone: fields.text('contactPhone'),
              note: fields.text('contactNote'),
              preferred: preferred,
            ),
          );
          ref.invalidate(customerContactsProvider(_key));
          return switch (outcome.problem) {
            null => null,
            final problem => customerContactProblemText(l10n, problem),
          };
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('customer-contact-name'),
            controller: fields['contactName'],
            fieldKey: 'contactName',
            label: l10n.customerContactName,
            autofocus: true,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('customer-contact-function'),
            controller: fields['contactFunction'],
            fieldKey: 'contactFunction',
            label: l10n.customerContactFunction,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('customer-contact-email'),
            controller: fields['contactEmail'],
            fieldKey: 'contactEmail',
            label: l10n.customerContactEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('customer-contact-phone'),
            controller: fields['contactPhone'],
            fieldKey: 'contactPhone',
            label: l10n.customerContactPhone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('customer-contact-note'),
            controller: fields['contactNote'],
            fieldKey: 'contactNote',
            label: l10n.customerContactNote,
          ),
          // a retired contact is offered for nothing new, so it is never made the preferred one
          if (!(contact?.retired ?? false))
            AppSwitchRow(
              key: const ValueKey('customer-contact-preferred'),
              title: l10n.customerContactPreferred,
              value: preferred,
              onChanged: (v) {
                preferred = v;
                refresh();
              },
            ),
        ],
      ),
    );
  }

  /// Asks before [contact] is erased, then erases it.
  Future<void> _erase(BuildContext context, WidgetRef ref, CustomerContact contact) async {
    final sure = await askCustomerContactErase(context, contact.name);
    if (!sure || !context.mounted) return;
    final problem = await ref.read(customerContactCommandsProvider).erase(workspaceId, contact.id);
    if (context.mounted) _done(context, ref, problem);
  }

  /// One contact: who, what they do and how they are reached; with [canManage] its editor and its two actions.
  Widget _tile(BuildContext context, WidgetRef ref, CustomerContact c) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('customer-contact-${c.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(c.preferred ? Icons.star_outline : Icons.person_outline),
      title: Text(c.name),
      subtitle: Text([
        c.function,
        c.email,
        c.phone,
        if (c.preferred) l10n.customerContactPreferredMark,
        if (c.retired) l10n.customerContactRetiredMark,
      ].where((p) => p.isNotEmpty).join(' · ')),
      onTap: canManage ? () => _edit(context, ref, c) : null,
      trailing: canManage
          ? Wrap(
              spacing: AppSpacing.xs,
              children: [
                TextButton(
                  key: ValueKey('customer-contact-retire-${c.id}'),
                  onPressed: () async {
                    final problem = await ref
                        .read(customerContactCommandsProvider)
                        .setRetired(workspaceId, c.id, retired: !c.retired);
                    if (context.mounted) _done(context, ref, problem);
                  },
                  child: Text(c.retired ? l10n.customerContactRestore : l10n.customerContactRetire),
                ),
                TextButton(
                  key: ValueKey('customer-contact-erase-${c.id}'),
                  onPressed: () => _erase(context, ref, c),
                  child: Text(l10n.customerContactErase),
                ),
              ],
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('customer-contacts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(l10n.customerContactsTitle, style: theme.textTheme.titleSmall),
        const FormGap.small(),
        AsyncReadBody<List<CustomerContact>>.part(
          value: ref.watch(customerContactsProvider(_key)),
          onRetry: () => ref.invalidate(customerContactsProvider(_key)),
          data: (contacts) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (contacts.isEmpty) Text(l10n.customerContactsNone, key: const ValueKey('customer-contacts-none')),
              for (final c in contacts) _tile(context, ref, c),
            ],
          ),
        ),
        if (canManage)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('customer-contact-add'),
              onPressed: () => _edit(context, ref, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.customerContactAdd),
            ),
          ),
      ],
    );
  }
}
