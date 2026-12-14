// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the lines a German receipt prints of its TSE (AEAO zu § 146a Nr. 2.4.4): the transaction number, its start
// and end as the TSE returned them, the signature counter and value, the serial numbers of the TSE and of the
// till; during an outage (Nr. 1.14.2) the mark of the failure instead, and no number.
import '../../../l10n/app_localizations.dart';
import '../domain/counter_receipt_tse.dart';

/// The receipt's TSE lines, each a word of [l10n] and the TSE's value as it came.
List<String> tseReceiptLines(AppLocalizations l10n, CounterReceiptTse tse) =>
    tse.signed
    ? [
        l10n.tillTseTransaction('${tse.number ?? ''}'),
        if (tse.timeStart.isNotEmpty) l10n.tillTseStart(tse.timeStart),
        if (tse.timeEnd.isNotEmpty) l10n.tillTseEnd(tse.timeEnd),
        l10n.tillTseCounter('${tse.signatureCounter ?? ''}'),
        l10n.tillTseSignature(tse.signature),
        l10n.tillTseSerial(tse.tssSerial),
        l10n.tillTseClient(tse.clientSerial),
      ]
    : [l10n.tillTseFailed, if (tse.outageStartedAt.isNotEmpty) l10n.tillTseOutageSince(tse.outageStartedAt)];
