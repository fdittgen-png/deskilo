// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business cancels a person's booking from the roster (1237). The sheet says that a cancellation by the business is
// never late and that a paid deposit is returned in full; where the deposit is arrhes (the country's catalogue says
// so), it adds the compensation the business owes, prefilled with the arrhes and editable down to nothing. The server
// decides the side from the caller and checks the compensation again; an answer that never came is sent again with the
// same request, so nothing is cancelled or compensated twice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/amount_input.dart' show readAmountInput;
import '../../../core/i18n/app_format.dart' show AppFormat;
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/business_cancel_commands.dart';
import '../domain/business_cancel.dart';
import '../domain/session_roster.dart';
import '../providers/open_places_providers.dart' show openPlacesProvider;
import '../providers/session_roster_providers.dart';
import 'roster_refusal_text.dart';

/// The field key of the compensation, under which its problem is reported.
const _compensationKey = 'businessCancelCompensation';

/// The business's cancel sheet, opened from a booked place of the roster.
abstract final class BusinessCancelSheet {
  /// Reads what the sheet offers for [place] and opens it; true when the booking was cancelled. When the offer cannot
  /// be read, says so and opens nothing.
  static Future<bool> open(BuildContext context, WidgetRef ref, {required String workspaceId,
      required RosterPlace place}) async {
    final l10n = context.l10n;
    final BusinessCancelOffer offer;
    try {
      offer = await ref.read(businessCancelOfferProvider((workspaceId: workspaceId, bookingId: place.bookingId)).future);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the business cancel offer was not read', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, knownRefusalText(l10n, e) ?? l10n.sessionBusinessCancelUnreadable);
      return false;
    }
    if (!context.mounted) return false;
    final form = _BusinessCancelForm(offer, locale: appFormatOf(context).locale);
    return showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionBusinessCancelTitle,
        submitLabel: l10n.sessionBusinessCancelSubmit,
        submitKey: const ValueKey('business-cancel-submit'),
        onDispose: form.dispose,
        validate: () => form.problems(l10n, appFormatOf(ref.context)),
        onSubmit: () async {
          final outcome = await ref
              .read(businessCancelCommandsProvider)
              .cancel(workspaceId, bookingId: place.bookingId, compensationMinor: form.compensation() ?? 0);
          switch (outcome) {
            case BusinessCancelDone(:final answer):
              ref
                ..invalidate(sessionRosterProvider)
                ..invalidate(rosterDayProvider)
                ..invalidate(openPlacesProvider);
              if (ref.context.mounted) {
                AppSnack.success(
                  ref.context,
                  answer.compensationInvoiceId == null
                      ? l10n.sessionBusinessCancelDone(place.person)
                      : l10n.sessionBusinessCancelDoneCompensated(place.person),
                );
              }
              return null;
            case BusinessCancelRefused(:final error):
              return knownRefusalText(l10n, error) ?? sessionNotDoneText(l10n, error);
            case BusinessCancelLost():
              // the same booking keeps its request id: submitting again asks for the first answer
              return l10n.sessionRosterLost;
          }
        },
        builder: (context, refresh) => form.build(context, place.person),
      ),
    );
  }
}

/// What the business's cancel sheet holds while it is open: the offer it was opened with and the compensation typed.
/// Kept apart from the sheet so its rules are tested without a server.
class _BusinessCancelForm {
  /// The form of [offer], its compensation prefilled in [locale]'s way of writing an amount.
  _BusinessCancelForm(this.offer, {required this.locale})
    : compensationText = TextEditingController(
        text: offer.offersCompensation
            ? amountInputText(offer.compensationMinor, currency: offer.currency!, locale: locale)
            : '',
      );

  final BusinessCancelOffer offer;
  final String locale;
  final TextEditingController compensationText;

  /// The compensation to send, in minor units: 0 when none is offered, null when what is typed is not an amount.
  int? compensation() {
    if (!offer.offersCompensation) return 0;
    if (compensationText.text.trim().isEmpty) return 0;
    return readAmountInput(compensationText.text, locale: locale, currency: offer.currency!, allowNegative: false).minor;
  }

  /// The compensation's problem in words, under its field; empty when the sheet may be sent.
  FieldErrors problems(AppLocalizations l10n, AppFormat format) {
    if (!offer.offersCompensation) return const {};
    final currency = offer.currency!;
    final read = readAmountInput(compensationText.text, locale: locale, currency: currency, allowNegative: false);
    if (read.problem case final p?) return {_compensationKey: amountInputProblemText(l10n, p, currency: currency)};
    return switch (compensationProblem(compensation(), offer.depositMinor!)) {
      null => const {},
      CompensationProblem.invalid => {_compensationKey: l10n.amountFieldNotANumber},
      CompensationProblem.overDeposit => {
        _compensationKey: l10n.sessionBusinessCancelCompensationOver(format.money(offer.depositMinor!, currency: currency)),
      },
    };
  }

  /// The sheet's lines for [person]: what the business's cancellation means, what it returns, and the compensation
  /// where one is owed.
  List<Widget> build(BuildContext context, String person) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final deposit = offer.depositMinor;
    return [
      Text(l10n.sessionBusinessCancelBody(person), key: const ValueKey('business-cancel-body')),
      if (offer.returnsPaidDeposit) ...[
        const FormGap(),
        Text(
          deposit != null && offer.currency != null
              ? l10n.sessionBusinessCancelDepositReturned(format.money(deposit, currency: offer.currency))
              : l10n.sessionBusinessCancelDepositReturnedAny,
          key: const ValueKey('business-cancel-deposit'),
        ),
      ],
      if (offer.offersCompensation) ...[
        const FormGap(),
        AppAmountField(
          key: const ValueKey('business-cancel-compensation'),
          controller: compensationText,
          fieldKey: _compensationKey,
          label: l10n.sessionBusinessCancelCompensation,
          currency: offer.currency!,
          allowNegative: false,
          helper: l10n.sessionBusinessCancelCompensationHelp(format.money(deposit!, currency: offer.currency)),
        ),
      ],
    ];
  }

  /// Lets go of the typed text once the sheet is gone.
  void dispose() => compensationText.dispose();
}
