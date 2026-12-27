// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Close the rest" of an order, buying and selling: one small form with the
// reason, what closing means above it, and the words of a refusal.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/order_rest_refusal.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/order_closed_rest.dart';

/// The one field of the form.
const _reason = 'reason';

/// Asks why the rest is closed under [hint], which says what closing does, with [reader], who else reads the reason, and
/// sends it through [close]. [facts] is read with the form's own ref: what the person sees before confirming, and whether it is
/// there yet; the confirmation waits until it is. What [close]
/// answers is the refusal in words, shown in the form; null closes the form. One form sends one request identity.
Future<void> showCloseRestSheet(
  BuildContext context, {
  required String hint,
  required int maxLength,
  Widget? reader,
  ({bool ready, Widget shown}) Function(WidgetRef ref)? facts,
  required Future<String?> Function(WidgetRef ref, String reason, String requestId) close,
}) => showTask<bool>(
  context,
  size: TaskSize.standard,
  builder: (_) => _CloseRestForm(hint: hint, maxLength: maxLength, reader: reader, facts: facts, close: close),
);

/// The form of [showCloseRestSheet]. It is built again when what [facts] watches changes, and keeps what was typed.
class _CloseRestForm extends ConsumerStatefulWidget {
  const _CloseRestForm({
    required this.hint,
    required this.maxLength,
    required this.reader,
    required this.facts,
    required this.close,
  });

  final String hint;
  final int maxLength;
  final Widget? reader;
  final ({bool ready, Widget shown}) Function(WidgetRef ref)? facts;
  final Future<String?> Function(WidgetRef ref, String reason, String requestId) close;

  @override
  ConsumerState<_CloseRestForm> createState() => _CloseRestFormState();
}

/// Holds the reason and the one request identity of the form.
class _CloseRestFormState extends ConsumerState<_CloseRestForm> {
  final _fields = FormControllers();
  final _requestId = newRequestId();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = widget.facts?.call(ref);
    return AppFormSheet(
      title: l10n.orderRestClose,
      submitLabel: l10n.orderRestClose,
      submitKey: const ValueKey('close-rest-confirm'),
      submitWaits: !(now?.ready ?? true),
      onDispose: _fields.dispose,
      validate: () => _fields.values[_reason]!.isEmpty ? {_reason: l10n.orderRestReason} : const {},
      onSubmit: () => widget.close(ref, _fields.values[_reason]!, _requestId),
      builder: (context, refresh) => [
        Text(widget.hint, key: const ValueKey('close-rest-hint')),
        if (now != null) ...[const FormGap.small(), now.shown, const FormGap.small()],
        ?widget.reader,
        AppTextField(
          key: const ValueKey('close-rest-reason'),
          controller: _fields[_reason],
          fieldKey: _reason,
          label: l10n.orderRestReason,
          maxLength: widget.maxLength,
        ),
      ],
    );
  }
}

/// The words for [word], one of [RestRefusalWords]; null for any other. [amount] writes what is to be paid back.
String? restRefusalWords(AppLocalizations l10n, String? word, {String amount = ''}) => switch (word) {
  RestRefusalWords.noReason => l10n.orderRestReason,
  RestRefusalWords.closed => l10n.orderRestRefusedClosed,
  RestRefusalWords.nothingLeft => l10n.orderRestRefusedNothingLeft,
  RestRefusalWords.nothingReceived => l10n.orderRestRefusedNothingReceived,
  RestRefusalWords.nothingDelivered => l10n.orderRestRefusedNothingDelivered,
  RestRefusalWords.cancelled => l10n.orderRestRefusedCancelled,
  RestRefusalWords.invoiced => l10n.orderRestRefusedInvoiced,
  RestRefusalWords.advance => l10n.orderRestRefusedAdvance(amount),
  RestRefusalWords.stale => l10n.orderRestStale,
  _ => null,
};

/// Why the server did not close the rest of a purchase order, in words; null when it did not say.
String? purchaseRestRefusal(AppLocalizations l10n, Object error) =>
    restRefusalWords(l10n, orderRestRefusalWord(error));

/// "Closed · 6 of 8 received"; "Closed" alone when [count] has no one unit.
String purchaseRestClosedText(AppLocalizations l10n, AppFormat format, RestCount? count) => switch (count) {
  (:final done, :final ordered) => l10n.orderRestClosedReceived(format.quantity(done), format.quantity(ordered)),
  null => l10n.orderRestClosed,
};

/// "Closed · 6 of 8 delivered"; "Closed" alone when [count] has no one unit.
String salesRestClosedText(AppLocalizations l10n, AppFormat format, RestCount? count) => switch (count) {
  (:final done, :final ordered) => l10n.orderRestClosedDelivered(format.quantity(done), format.quantity(ordered)),
  null => l10n.orderRestClosed,
};
