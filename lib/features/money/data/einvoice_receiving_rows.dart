// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/einvoice_receiving.dart';

/// Reads the answer of the function with its HTTP [status]. Only the shapes the check answers with are believed: a
/// function that does not know the check answers something else, which is no failure of the access.
EInvoiceConnection eInvoiceConnectionFromAnswer(int status, Object? body) {
  final answer = body is Map ? body : const <Object?, Object?>{};
  return switch ((status, answer['ok'], answer['error'])) {
    (200, true, _) => EInvoiceConnection(
      companyName: switch (answer['company_name']) {
        final String name when name.trim().isNotEmpty => name.trim(),
        _ => null,
      },
      live: answer['live'] is bool ? answer['live']! as bool : null,
      numberMatches: answer['number_matches'] is bool ? answer['number_matches']! as bool : null,
    ),
    (200, false, 'access_refused') => const EInvoiceConnection(failure: ConnectionFailure.accessRefused),
    (200, false, 'not_reachable') => const EInvoiceConnection(failure: ConnectionFailure.notReachable),
    (200, false, 'unexpected_answer') => const EInvoiceConnection(failure: ConnectionFailure.unexpectedAnswer),
    (403, _, _) => const EInvoiceConnection(failure: ConnectionFailure.notAllowed),
    (409, _, 'not_configured') => const EInvoiceConnection(failure: ConnectionFailure.incomplete),
    _ => const EInvoiceConnection(failure: ConnectionFailure.notYet),
  };
}

/// Reads the answer of einvoice_receiving_v1.
EInvoiceReceiving eInvoiceReceivingFromRow(Object? answer) {
  final row = answer is Map ? answer : const <Object?, Object?>{};
  return EInvoiceReceiving(
    receiving: row['receiving'] == true,
    everOn: switch (row['ever_on']) {
      final bool said => said,
      _ => null,
    },
    lastAskedAt: DateTime.tryParse('${row['last_success_at']}'),
    problem: switch (row['last_error']) {
      {'kind': final Object? kind} => ReceivingProblem.fromWire(kind),
      _ => null,
    },
  );
}
