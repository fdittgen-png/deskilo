// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the inquiries to a space: one started with its inbox row, its replies, the lists the person and the
// workspace see, and a request id that answers the same send again (#3745, 0721).
import '../demo_inquiry_requests.dart';
import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerInquiries {
  DemoMessengerInquiries(this._b);

  final DemoMessengerBook _b;

  /// #3745 -- the inquiry sends' request ids, as 0721 keeps them.
  final _requests = DemoInquiryRequests();

  String start(String workspace, String body, {String? requestId}) {
    _b.guard();
    final digest = 'start|$workspace|${body.trim()}';
    if (_requests.repeat(requestId, digest) case final id?) return id;
    final id = 'inquiry-${_b.nextNumber()}';
    final key = demoThreadKey(MessageContextKind.inquiryOut, id);
    _b.post(key, _b.message(body, kind: MessageKind.inquiryMessage));
    // #4845 -- the Demo's hosts answer at once.
    final answer = _b.inquiryAnswers[workspace];
    if (answer != null) {
      final n = _b.nextNumber();
      _b.post(
        key,
        ContextMessage(
          id: 'msg-$n',
          kind: MessageKind.inquiryMessage,
          body: answer.body,
          mine: false,
          authorName: answer.host,
          createdAt: _b.now.add(Duration(minutes: n)),
        ),
      );
    }
    _b.inboxRows.insert(
      0,
      demoInquiryRow(
        workspace,
        id,
        answer?.body ?? body,
        _b.now,
        name: _b.spaceNames[workspace],
        unread: answer == null ? 0 : 1,
      ),
    );
    _requests.remember(requestId, digest, id);
    return id;
  }

  String reply(String inquiry, String body, {String? requestId}) {
    _b.guard();
    final digest = 'reply|$inquiry|${body.trim()}';
    if (_requests.repeat(requestId, digest) case final id?) return id;
    final message = _b.message(body, kind: MessageKind.inquiryMessage);
    _b.post(demoThreadKey(MessageContextKind.inquiryOut, inquiry), message);
    _requests.remember(requestId, digest, message.id);
    return message.id;
  }

  /// The inquiries to [workspace]: those a test names, and those its hosts have in their inbox.
  List<InquirySummary> ofWorkspace(String workspace) {
    _b.guard();
    return [
      for (final i in _b.inquiries)
        if (i.workspaceId == workspace) i,
      for (final row in _b.inboxRows)
        if (row['context_kind'] == MessageContextKind.inquiryIn.wire && row['workspace_id'] == workspace)
          InquirySummary.fromRow({
            ...row,
            'id': row['context_id'],
            'requester_name': row['title'],
          }),
    ];
  }

  List<ContextMessage> messages(String inquiry) {
    _b.guard();
    return _b.thread(MessageContextKind.inquiryOut, inquiry);
  }
}
