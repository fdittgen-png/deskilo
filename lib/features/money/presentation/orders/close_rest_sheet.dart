// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Close the rest" of an order, buying and selling: one small form with the
// reason, what closing means above it, and the words of a refusal.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/codes/pg_code.dart';
import '../../../../core/data/server_error.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/order_closed_rest.dart';

/// Asks why the rest is closed under [hint], which says what closing does, and sends it through [close]. What [close]
/// answers is the refusal in words, shown in the form; null closes the form. One form sends one request identity.
Future<void> showCloseRestSheet(
  BuildContext context, {
  required String hint,
  required int maxLength,
  required Future<String?> Function(WidgetRef ref, String reason, String requestId) close,
}) async {
  final l10n = context.l10n;
  final reason = FormControllers();
  final requestId = newRequestId();
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.orderRestClose,
      submitLabel: l10n.orderRestClose,
      submitKey: const ValueKey('close-rest-confirm'),
      onDispose: reason.dispose,
      validate: () => reason.values['reason']!.isEmpty ? {'reason': l10n.orderRestReason} : const {},
      onSubmit: () => close(ref, reason.values['reason']!, requestId),
      builder: (context, refresh) => [
        Text(hint, key: const ValueKey('close-rest-hint')),
        AppTextField(
          key: const ValueKey('close-rest-reason'),
          controller: reason['reason'],
          fieldKey: 'reason',
          label: l10n.orderRestReason,
          maxLength: maxLength,
        ),
      ],
    ),
  );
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
  _ => null,
};

/// Why the server did not close the rest of a purchase order, in words; null when it did not say.
String? purchaseRestRefusal(AppLocalizations l10n, Object error) {
  final code = serverErrorCode(error);
  if (code == PgCode.serializationFailure) return l10n.orderRestStale;
  if (code != DkCode.dkg32) return null;
  return switch (jsonDecode(serverErrorDetails(error) ?? 'null')) {
    {'reason': final String word} => restRefusalWords(l10n, word),
    _ => null,
  };
}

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
