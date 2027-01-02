// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The four short tasks the studio's desk runs on a customer: sell a pass, grant one for free, freeze one, and give a
// session back. Which of them a person is offered follows the rights the server checks (issuing invoices for a sale,
// managing the services for the other three); the server checks them again on every call, so a right taken away
// between opening a task and confirming it is refused there with nothing written. Giving a session back restores what
// the person holds; it never moves money.
import '../../workspace/domain/workspace_permission.dart';

/// One task of the desk on a customer.
enum DeskTask {
  /// Sell a session product: an invoice is issued, the pass is active once it is paid.
  sell,

  /// Grant a session product for free, saying why.
  grant,

  /// Freeze a held pass for dates from today on; its end moves by as many days.
  freeze,

  /// Give back the session one use took, saying why.
  giveBack,
}

/// The tasks a person holding [held] is offered while the session passes are on ([passesOn]); none while they are off.
/// The server is the judge: this only keeps a task that would be refused off the menu.
Set<DeskTask> deskTasksFor({required bool passesOn, required Set<WorkspacePermission> held}) => {
  if (passesOn && held.contains(WorkspacePermission.issueInvoices)) DeskTask.sell,
  if (passesOn && held.contains(WorkspacePermission.manageServices)) ...{
    DeskTask.grant,
    DeskTask.freeze,
    DeskTask.giveBack,
  },
};

/// Whether a person holding [held] is offered to end a customer's monthly subscription: the right the server asks for it.
bool mayEndSubscriptions({required bool passesOn, required Set<WorkspacePermission> held}) =>
    passesOn && held.contains(WorkspacePermission.issueInvoices);

/// Why a task's form cannot be sent yet.
enum DeskTaskProblem {
  /// No product was chosen.
  productMissing,

  /// No reason was given where one is asked.
  reasonMissing,

  /// The reason is longer than the server keeps.
  reasonTooLong,

  /// The freeze has no dates, or ends before it starts.
  datesMissing,

  /// The freeze starts before today.
  datesPast,

  /// No session to give back was chosen.
  useMissing,
}

/// The longest reason the server keeps (its check on the grant and the give-back).
const deskTaskReasonMax = 200;

/// Whether [reason] may be sent: given, and no longer than the server keeps.
DeskTaskProblem? deskReasonProblem(String reason) {
  final text = reason.trim();
  if (text.isEmpty) return DeskTaskProblem.reasonMissing;
  if (text.length > deskTaskReasonMax) return DeskTaskProblem.reasonTooLong;
  return null;
}

/// Whether a freeze from [from] to [to] may be sent on the business's [today] (a day, no time): both given, in order,
/// from today on.
DeskTaskProblem? deskFreezeProblem(DateTime? from, DateTime? to, DateTime today) {
  if (from == null || to == null || to.isBefore(from)) return DeskTaskProblem.datesMissing;
  if (from.isBefore(today)) return DeskTaskProblem.datesPast;
  return null;
}

/// What the server answered to a give-back: the sessions now left on the pass (null for a membership), and whether it
/// was the answer to a request sent before.
typedef DeskGiveBackDone = ({int? sessionsLeft, bool replayed});

/// Where the desk's tasks are sent: the server, or a fake in the tests. Each call carries the request id of its intent;
/// the same id with the same content is answered once, never done twice.
abstract interface class DeskTasksPort {
  /// Sells [productId] to [holderId]: valid when its invoice is paid, or at once, paid later, for [creditReason].
  /// [start] is the first day of a membership with a price, the first of the next month; null starts it today.
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    String? creditReason,
    DateTime? start,
  });

  /// Grants [productId] to [holderId] for free, for [reason].
  Future<void> grant(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    required String reason,
  });

  /// Freezes [entitlementId] from [from] to [to], business days.
  Future<void> freeze(
    String workspaceId, {
    required String requestId,
    required String entitlementId,
    required DateTime from,
    required DateTime to,
  });

  /// Gives back the session [useId] took, for [reason].
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  });

  /// Ends the monthly subscription [subscriptionId], read at [revision], from the day [from] on.
  Future<void> endSubscription(
    String workspaceId, {
    required String requestId,
    required String subscriptionId,
    required int revision,
    required DateTime from,
  });
}
