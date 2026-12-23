// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice of a hired room made at once in the Demo, by the same commands its other invoices are made with, so it stands
// among them and its receipt is found by the request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import '../../../features/money/domain/standalone_invoice.dart';
import '../../../features/sessions/data/in_memory_session_room_hire.dart' show IssueRoomHire;
import '../data/demo_money.dart';
import '../data/money/standalone/demo_standalone_domain.dart';
import '../demo_clock.dart' show demoDateOf;
/// Issues a hired room on an invoice in [money]: one line with what is charged, named [name] and the room's name in [rooms].
IssueRoomHire demoRoomHireIssuer(DemoMoney money, {required String name, required Map<String, String> rooms, String? serviceId}) =>
    (workspaceId, {required memberId, required roomId, required terms, required charge, required requestId}) async {
      final commands = money.standaloneInvoiceCommands;
      final today = demoDateOf(money.clock());
      final saved = await commands.saveDraft(
        workspaceId: workspaceId,
        draft: StandaloneDraft(subjectMemberId: memberId, serviceDate: today, dueOn: today, lines: [
          StandaloneLine(
            description: '$name: ${rooms[roomId] ?? roomId}',
            quantity: '1',
            unitCode: lineUnitPiece,
            unitLabel: 'pc',
            unEceCode: 'H87',
            unitPrice: minorToText(charge.amountMinor, charge.currency),
            grossPrice: true,
            serviceId: serviceId,
          ),
        ]),
      );
      return commands.issue(workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision, requestId: requestId);
    };
