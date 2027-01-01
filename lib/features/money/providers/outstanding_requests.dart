// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The requests for more half days a person sent and whose answer did not come: each goes under its id again, also from a
// form opened anew.
import 'outstanding_attempts.dart';

/// A request for more half days that was sent: how many, and the id it goes under again.
typedef QuotaAttempt = ({String requestId, int halfDays});

/// The unanswered requests for more half days, by their workspace and month.
final outstandingQuotaRequestsProvider =
    outstandingAttemptsProvider<QuotaAttempt>();
