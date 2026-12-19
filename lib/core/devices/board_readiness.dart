// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- an install (or a configuration) is finished only once the board works: after its restart the SAME board
// (its id) says hello on its cable, says where it stands with its installation, and says it is ready: the first screen
// of its use drawn, for the use and the settings' revision that were written. Each sign has its own bounded wait
// (board_ready_waits.dart), named while it runs; a wait that runs out says which sign did not come, and what came
// instead (another board, another use, older settings).
import 'dart:async';

import '../failure/app_failure.dart' show TypedRefusal;
import 'board_ready_waits.dart';
import 'data/usb_link_hello.dart';
import 'usb_link_host.dart';

/// Why a board is not taken for ready.
enum BoardNotReadyProblem {
  /// The wait for the sign ran out.
  timedOut,

  /// Another board said hello where the one written was expected.
  otherBoard,

  /// The board is ready on another use than the one written.
  otherRole,

  /// The board is ready on settings of another revision than the ones written.
  otherRevision,
}

class BoardNotReady implements TypedRefusal {
  const BoardNotReady(this.wait, this.problem, [this.said = '']);

  /// The sign that did not come.
  final ReadyWait wait;
  final BoardNotReadyProblem problem;

  /// What came instead: the other board's id, or the use it is ready on.
  final String said;

  @override
  String toString() => 'BoardNotReady: ${wait.name} ${problem.name} $said';
}

/// What is waited for: the board [boardId] (null: the first board taken after the write names it), ready on [role]
/// and [revision] when they are given.
typedef BoardReadyExpectation = ({String? boardId, String? role, int? revision});

/// Waits on [host] until the board of [expect] is ready, each sign within its wait of [waits]; [step] is told each wait
/// as it begins, and [named] the board's id once the board taken after the write names it (a wait resumed later waits for
/// that id). Returns the board's last hello. Throws [BoardNotReady].
Future<UsbLinkBoardHello> awaitBoardReady(
  UsbLinkHost host,
  BoardReadyExpectation expect, {
  required ReadyWaits waits,
  void Function(ReadyWait wait)? step,
  void Function(String id)? named,
  Duration unit = ReadyWaits.second,
}) {
  final done = Completer<UsbLinkBoardHello>();
  var id = expect.boardId;
  ReadyWait? waiting;
  Timer? timer;
  BoardNotReadyProblem? seen;
  var seenSaid = '';
  StreamSubscription<UsbLinkBoardHello>? adopted;

  void finish({UsbLinkBoardHello? hello, BoardNotReady? refused}) {
    if (done.isCompleted) return;
    timer?.cancel();
    if (refused != null) {
      done.completeError(refused);
    } else {
      done.complete(hello);
    }
  }

  void begin(ReadyWait w) {
    if (waiting == w) return;
    waiting = w;
    seen = null;
    timer?.cancel();
    timer = Timer(waits.of(w, unit: unit), () => finish(refused: BoardNotReady(w, seen ?? BoardNotReadyProblem.timedOut, seenSaid)));
    step?.call(w);
  }

  void check() {
    if (done.isCompleted) return;
    final hello = id == null ? null : host.boards.values.map((b) => b.hello).where((h) => h?.id == id).firstOrNull;
    if (hello == null) return begin(ReadyWait.hello);
    if (hello.state == null) return begin(ReadyWait.state);
    final ready = hello.ready;
    if (ready == null) return begin(ReadyWait.ready);
    begin(ReadyWait.ready);
    if (expect.role case final role? when ready.role != role) {
      (seen, seenSaid) = (BoardNotReadyProblem.otherRole, ready.role);
      return;
    }
    if (expect.revision case final revision? when ready.revision != revision) {
      (seen, seenSaid) = (BoardNotReadyProblem.otherRevision, '${ready.revision}');
      return;
    }
    finish(hello: hello);
  }

  adopted = host.adopted.listen((hello) {
    if (id == null) {
      id = hello.id;
      named?.call(hello.id);
    } else if (hello.id != id) {
      // the board taken after the write is not the one written
      finish(refused: BoardNotReady(ReadyWait.hello, BoardNotReadyProblem.otherBoard, hello.id));
      return;
    }
    check();
  });
  host.addListener(check);
  check();
  return done.future.whenComplete(() {
    timer?.cancel();
    host.removeListener(check);
    unawaited(adopted?.cancel());
  });
}
