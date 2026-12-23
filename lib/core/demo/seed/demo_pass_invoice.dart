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

/// Issues the invoice of [sold] to [holderId] in [money]'s books, one line at its price with VAT, due today.
Future<void> issueDemoPassInvoice(
  DemoMoney money,
  String workspaceId, {
  required String requestId,
  required String holderId,
  required DemoPassSold sold,
}) async {
  final commands = money.standaloneInvoiceCommands;
  final today = demoDateOf(money.clock());
  final saved = await commands.saveDraft(
    workspaceId: workspaceId,
    draft: StandaloneDraft(subjectMemberId: holderId, serviceDate: today, dueOn: today, lines: [
      StandaloneLine(
        description: sold.name,
        quantity: '1',
        unitCode: lineUnitPiece,
        unitLabel: 'pc',
        unEceCode: 'H87',
        unitPrice: minorToText(sold.priceMinor, sold.currency),
        grossPrice: true,
        serviceId: sold.serviceId,
      ),
    ]),
  );
  await commands.issue(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
    requestId: 'pass-$requestId',
  );
}
