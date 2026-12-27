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
  /// the person [by] who did it, when the Demo knows them.
  void note(String orderId, Enum kind, {int? revision, String? reason, String? invoiceNumber, DemoOrderActor? by}) =>
      _add(orderId, kind, _clock(), {
        'member_id': ?by?.memberId,
        'actor': ?by?.name,
        'revision': ?revision,
        'reason': ?reason,
        'invoice_number': ?invoiceNumber,
      });

  /// Dates all that is noted of the seeded order [orderId] so far to [at], a moment before the Demo opened.
  void datedBack(String orderId, DateTime at) {
    for (final event in _byOrder[orderId] ?? const <Map<String, Object?>>[]) {
      event['at'] = at.toUtc().toIso8601String();
    }
  }

  /// Notes that the delivery [id] of [orderId] was made or its carrier said ([kind]), [at] a moment or now.
  void noteDelivery(String orderId, Enum kind, String id, {DateTime? at}) =>
      _add(orderId, kind, at ?? _clock(), {'delivery_id': id});

  /// Keeps one event of [orderId] with the [facts] its kind carries.
  void _add(String orderId, Enum kind, DateTime at, Map<String, Object?> facts) =>
      _byOrder.putIfAbsent(orderId, () => []).add({'kind': kind.name, 'at': at.toUtc().toIso8601String(), ...facts});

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
