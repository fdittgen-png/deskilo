// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads about the money before they press: the price, the length, the practitioner and the deposit of an
// appointment, and what its cancellation does to a deposit or to the price. The word for the deposit is the one of the
// invoice, as the server says it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/appointment_terms.dart';
import '../domain/appointments.dart';
import '../providers/session_booking_providers.dart';

/// What cancelling an appointment does to the money, a line for each fact; none when it costs nothing and no deposit was
/// paid. [terms] null says that it could not be read.
List<String> cancelTermsLines(AppLocalizations l10n, AppFormat format, CancelTerms? terms) {
  if (terms == null) return [l10n.cancelTermsUnread];
  String spoken(int minor) => format.money(minor, currency: terms.currency);
  return [
    if (terms.depositMinor case final deposit?)
      switch ((terms.depositKept, terms.late, terms.arrhes)) {
        (true, _, false) => l10n.cancelTermsDepositKept(spoken(deposit)),
        (true, _, true) => l10n.cancelTermsDepositKeptArrhes(spoken(deposit)),
        (false, true, false) => l10n.cancelTermsDepositReturnedLate(spoken(deposit)),
        (false, true, true) => l10n.cancelTermsDepositReturnedLateArrhes(spoken(deposit)),
        (false, false, false) => l10n.cancelTermsDepositReturned(spoken(deposit)),
        (false, false, true) => l10n.cancelTermsDepositReturnedArrhes(spoken(deposit)),
      },
    if (terms.chargedMinor case final price?) l10n.cancelTermsPriceCharged(spoken(price)),
  ];
}

/// The price, the length, the practitioner and the deposit of an appointment, above the button that books it.
class AppointmentTermsLines extends ConsumerWidget {
  const AppointmentTermsLines({required this.workspaceId, required this.service, this.practitionerId, super.key});

  final String workspaceId;
  final AppointmentService service;

  /// Who gives the time picked; null while none is known, and nobody is named then.
  final String? practitionerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final key = (workspaceId: workspaceId, serviceId: service.id);
    final who = service.practitioners.where((p) => p.id == practitionerId).firstOrNull;
    return AsyncReadBody.part(
      value: ref.watch(appointmentTermsProvider(key)),
      onRetry: () => ref.invalidate(appointmentTermsProvider(key)),
      data: (terms) => Column(
        key: const ValueKey('appointment-terms'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in [
            if (terms != null)
              terms.priceMinor > 0
                  ? l10n.appointmentTermsPrice(format.money(terms.priceMinor, currency: terms.currency))
                  : l10n.appointmentTermsNoPrice,
            l10n.appointmentTermsLength('${service.durationMinutes}'),
            if (who != null) l10n.appointmentTermsWith(who.name),
            if (terms != null) ?_deposit(l10n, format, terms),
          ])
            Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(line)),
        ],
      ),
    );
  }

  /// The deposit with the day and the time it is due; null when none is asked.
  static String? _deposit(AppLocalizations l10n, AppFormat format, AppointmentTerms terms) {
    final until = terms.holdUntil;
    if (terms.depositMinor <= 0 || until == null) return null;
    final amount = format.money(terms.depositMinor, currency: terms.currency);
    final day = format.datesAndTime(DateShape.weekdayMonthDay, until);
    return terms.arrhes ? l10n.appointmentTermsDepositArrhes(amount, day) : l10n.appointmentTermsDeposit(amount, day);
  }
}
