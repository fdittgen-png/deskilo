// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice a pass sold at the Demo's desk writes, as the server's sale writes it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import '../data/demo_money.dart';
import '../data/money/standalone/demo_standalone_domain.dart';
import '../demo_clock.dart' show demoDateOf;

/// What the invoice says of the pass sold: its name, its price with VAT in minor units, and the service it belongs to ('' for
/// none).
typedef DemoPassSold = ({String name, int priceMinor, String currency, String serviceId});

/// Issues the invoice of [sold] to [holderId] in [money]'s books, one line at its price with VAT, due on [dueOn] (null:
/// today); answers its id, whose payment makes the pass active.
Future<String> issueDemoPassInvoice(
  DemoMoney money,
  String workspaceId, {
  required String requestId,
  required String holderId,
  required DemoPassSold sold,
  DateTime? dueOn,
}) async {
  final issued = await issueDemoInvoiceLine(
    money,
    workspaceId,
    requestId: 'pass-$requestId',
    memberId: holderId,
    dueOn: dueOn,
    line: (description: sold.name, minor: sold.priceMinor, currency: sold.currency, serviceId: sold.serviceId),
  );
  return issued.invoiceId;
}

/// Issues an invoice with the one [line] to [memberId] in the Demo's own invoices, by the commands
/// its other invoices are made with: its receipt is found by [requestId]. It is due on [dueOn] (null: today).
Future<StandaloneIssued> issueDemoInvoiceLine(
  DemoMoney money,
  String workspaceId, {
  required String requestId,
  required String memberId,
  required ({String description, int minor, String currency, String? serviceId}) line,
  DateTime? dueOn,
}) async {
  final commands = money.standaloneInvoiceCommands;
  final today = demoDateOf(money.clock());
  final saved = await commands.saveDraft(
    workspaceId: workspaceId,
    draft: StandaloneDraft(subjectMemberId: memberId, serviceDate: today, dueOn: dueOn ?? today, lines: [
      StandaloneLine(
        description: line.description,
        quantity: '1',
        unitCode: lineUnitPiece,
        unitLabel: 'pc',
        unEceCode: 'H87',
        unitPrice: minorToText(line.minor, line.currency),
        grossPrice: true,
        serviceId: line.serviceId,
      ),
    ]),
  );
  return commands.issue(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
    requestId: requestId,
  );
}
