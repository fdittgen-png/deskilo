// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What adding a client to a class does now, in words, before the tap: booked for its day, checked in as well, or waiting;
// what pays, or what stays open; and why nothing can be done. While it is read a grey line stands in its place, and a
// read that failed says so: no price is shown that was not read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/client_booking.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import 'class_price_words.dart';

/// The day and the time of [at] on the business's clock.
String clientDateText(AppFormat format, DateTime at) =>
    '${format.dates(DateShape.weekdayMonthDay).format(format.wall(at))}, ${format.time(at)}';

/// The lines of a place read by [read]: what [act] does for [client], and what pays.
class ClientPlaceLines extends StatelessWidget {
  const ClientPlaceLines({
    required this.read,
    required this.act,
    required this.client,
    required this.onRetry,
    super.key,
  });

  final AsyncValue<ClientPlace> read;

  /// What the submit does; null when nothing can be done.
  final ClientPlaceAct? act;

  /// Who is added, as the lines name them.
  final String client;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => switch (read) {
    AsyncData(:final value, isLoading: false) => _lines(context, value),
    AsyncError(:final error) => ReadFailureBanner(
      error: error,
      onRetry: onRetry,
      retryKey: const ValueKey('add-client-retry'),
    ),
    _ => const _WaitingLine(),
  };

  Widget _lines(BuildContext context, ClientPlace place) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final pays = act == ClientPlaceAct.book || act == ClientPlaceAct.checkIn ? _paysText(l10n, format, place) : null;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _actText(l10n, format, place),
            key: const ValueKey('add-client-now'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (pays != null) ...[
            const FormGap.small(),
            Text(pays, key: const ValueKey('add-client-pays')),
          ],
        ],
      ),
    );
  }

  /// What the tap does, or why there is none.
  String _actText(AppLocalizations l10n, AppFormat format, ClientPlace place) => switch (act) {
    ClientPlaceAct.checkIn => l10n.sessionAddClientChecksIn,
    ClientPlaceAct.book => l10n.sessionAddClientBooks(client, clientDateText(format, place.startsAt)),
    ClientPlaceAct.wait => l10n.sessionAddClientWaits(client),
    null when place.booked == SessionBookingState.waiting => l10n.sessionAddClientIsWaiting(client),
    null when place.booked != null => l10n.sessionAddClientHasPlace(client),
    null when place.full => l10n.sessionAddClientFull,
    null when place.needsPayer => l10n.sessionAddClientNeedsPass(client),
    // whoever only checks people in adds somebody from the check-in's opening on
    null => l10n.sessionAddClientOpens(clientDateText(format, place.checkInOpensAt)),
  };

  /// What pays for the place, or what stays open; null for a free class and for a reader who is not told.
  static String? _paysText(AppLocalizations l10n, AppFormat format, ClientPlace place) =>
      switch ((place.paysWith, place.price)) {
        (ClientPayer(:final name, :final left?), _) => l10n.sessionAddClientPaysLeft(left, _payerName(l10n, name)),
        (ClientPayer(:final name), _) => l10n.sessionAddClientPays(_payerName(l10n, name)),
        (null, final price?) => l10n.sessionAddClientOpen(classAmountText(l10n, format, price)),
        _ => null,
      };

  /// The payer's own name; a pass sold without one is called a pass.
  static String _payerName(AppLocalizations l10n, String name) => name.isEmpty ? l10n.rosterPaidPass : name;
}

/// The grey line that stands while the place is read; still, so it holds under reduced motion too.
class _WaitingLine extends StatelessWidget {
  const _WaitingLine();

  @override
  Widget build(BuildContext context) => Semantics(
    key: const ValueKey('add-client-reading'),
    label: context.l10n.sessionAddClientReading,
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: AppRadius.mdAll,
        ),
        // as high as the line it stands for, at the person's text size
        child: Text('', style: Theme.of(context).textTheme.titleSmall),
      ),
    ),
  );
}
