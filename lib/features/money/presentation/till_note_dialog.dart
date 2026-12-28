// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer of a sale and the customer's note: who the sale is made to, and what the receipt prints under the
// payment. The basket shows both under its lines and a till layout in its customer-and-note cell, each with the action
// that changes it; the note's dialog answers the note as typed (empty takes it away), or null when it was cancelled.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/counter_till.dart' show TillCustomer, tillNoteMaxLength;
import '../providers/till_providers.dart' show counterCustomerRequiredProvider, tillCustomersProvider;
import 'till_customer_picker.dart';
import 'till_session.dart';

/// The customer and the customer's note of the sale on [session]'s screen, and the actions that change them while the
/// sale is open. Offline, a sale keeps neither and the till says so; where the business names a customer on every sale,
/// the till says so while none is named. [centered] lays it out for a layout's cell.
class TillNoteControl extends ConsumerWidget {
  const TillNoteControl({
    super.key,
    required this.session,
    this.centered = false,
  });

  final TillSession session;
  final bool centered;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: Listenable.merge([
      session.note,
      session.customer,
      session.state,
      session.offline,
    ]),
    builder: (context, _) {
      final l10n = context.l10n;
      final align = centered ? TextAlign.center : TextAlign.start;
      if (session.offline.value.active) {
        return Text(
          key: const ValueKey('till-note-offline'),
          l10n.tillNoteOffline,
          textAlign: align,
        );
      }
      final s = session.state.value;
      final note = session.note.value;
      final who = session.customer.value;
      final open = s.sold == null && !s.unconfirmed && s.card == null;
      final required = ref.watch(
        counterCustomerRequiredProvider(session.workspaceId),
      );
      final customers =
          ref.watch(tillCustomersProvider(session.workspaceId)).value ??
          const [];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (who != null)
            Text(
              key: const ValueKey('till-customer-name'),
              who.name,
              textAlign: align,
            )
          else if (required)
            Text(
              key: const ValueKey('till-customer-required'),
              l10n.tillCustomerRequired,
              textAlign: align,
            ),
          if (open)
            TextButton.icon(
              key: const ValueKey('till-customer-edit'),
              onPressed: () => unawaited(_pickCustomer(context, customers)),
              icon: const Icon(Icons.person_search_outlined),
              label: Text(
                who == null ? l10n.tillCustomerAdd : l10n.invoicingColCustomer,
              ),
            ),
          if (note.isNotEmpty)
            Text(key: const ValueKey('till-note-text'), note, textAlign: align),
          if (open)
            TextButton.icon(
              key: const ValueKey('till-note-edit'),
              onPressed: () => unawaited(_edit(context, note)),
              icon: const Icon(Icons.edit_note),
              label: Text(note.isEmpty ? l10n.tillNoteAdd : l10n.tillNoteTitle),
            ),
        ],
      );
    },
  );

  Future<void> _pickCustomer(
    BuildContext context,
    List<TillCustomer> customers,
  ) async {
    final chosen = await pickTillCustomer(
      context,
      customers: customers,
      current: session.customer.value,
    );
    if (chosen != null) await session.setCustomer(chosen.$1);
  }

  Future<void> _edit(BuildContext context, String note) async {
    final next = await _askNote(context, initial: note);
    if (next != null) await session.setNote(next);
  }
}

/// Asks the customer's note, starting from [initial].
Future<String?> _askNote(BuildContext context, {required String initial}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: initial),
    );

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.tillNoteTitle),
      content: AppTextField(
        key: const ValueKey('till-note-field'),
        controller: _note,
        label: l10n.tillNoteTitle,
        helper: l10n.tillNoteHint,
        maxLines: 4,
        maxLength: tillNoteMaxLength,
        autofocus: true,
      ),
      actions: [
        TextButton(
          key: const ValueKey('till-note-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('till-note-save'),
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: Text(material.saveButtonLabel),
        ),
      ],
    );
  }
}
