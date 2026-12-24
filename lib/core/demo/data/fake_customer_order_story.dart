// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The story of each Demo order -- created, amended, confirmed, delivered,
// invoiced, cancelled -- as the in-memory order repository tells it, kept as
// the rows `customer_order_history_v1` answers and given a page at a time in
// the same shape, so the repository reads them back through the real reader and
// the Demo cannot drift from the server. Only a cancellation names its person:
// the Demo follows no other member behind an action.

/// The member of the business who acts in the Demo.
typedef DemoOrderActor = ({String memberId, String name});

/// The events of the Demo's orders, in the order they happened. The Demo order
/// repository notes one at each command and answers `history` from it.
class DemoOrderStory {
  DemoOrderStory(this._clock);

  final DateTime Function() _clock;
  final Map<String, List<Map<String, Object?>>> _byOrder = {};

  /// Notes that [kind] (an order event kind, by its name) happened to [orderId] now, with what that kind carries and
  /// the person [by] who did it, when the Demo knows them; [delivery] is the one it is about, and when it was made.
  void note(
    String orderId,
    Enum kind, {
    int? revision,
    String? reason,
    String? invoiceNumber,
    DemoOrderActor? by,
    ({String id, DateTime? at})? delivery,
  }) {
    _byOrder.putIfAbsent(orderId, () => []).add({
      'kind': kind.name,
      'at': (delivery?.at ?? _clock()).toUtc().toIso8601String(),
      'member_id': ?by?.memberId,
      'actor': ?by?.name,
      'revision': ?revision,
      'reason': ?reason,
      'invoice_number': ?invoiceNumber,
      'delivery_id': ?delivery?.id,
    });
  }

  /// The page of at most [limit] events of [orderId] before the cursor [before] (the newest without one), newest first,
  /// as the server answers it; no event for an order this story never saw. The Demo's cursor is the place of the page's
  /// last event in the story.
  Map<String, Object?> page(String orderId, {required int limit, Map<String, Object?>? before}) {
    final all = _byOrder[orderId] ?? const [];
    final end = before?['place'] as int? ?? all.length;
    final start = end > limit ? end - limit : 0;
    return {
      'events': all.sublist(start, end).reversed.toList(),
      'next': start == 0 ? null : {'place': start},
    };
  }
}
