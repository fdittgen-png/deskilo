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
    _b.post(
      demoThreadKey(MessageContextKind.inquiryOut, id),
      _b.message(body, kind: MessageKind.inquiryMessage),
    );
    _b.inboxRows.insert(0, demoInquiryRow(workspace, id, body, _b.now));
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

  List<InquirySummary> ofWorkspace(String workspace) {
    _b.guard();
    return [
      for (final i in _b.inquiries)
        if (i.workspaceId == workspace) i,
    ];
  }

  List<ContextMessage> messages(String inquiry) {
    _b.guard();
    return _b.thread(MessageContextKind.inquiryOut, inquiry);
  }
}
