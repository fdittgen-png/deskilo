// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/domain/personal_info.dart';
import '../domain/class_feed.dart';
import '../domain/class_feed_from_json.dart';
import '../domain/class_purchase.dart';

export '../domain/class_feed.dart';
export '../domain/class_purchase.dart';

/// The class directory as the app reaches it: the classes a person may book or a business publishes, booking and
/// cancelling a place, and buying one whose pass the person does not hold yet.
abstract interface class ClassDirectory {
  Future<ClassFeed> read(int offset, {String? booking});
  Future<void> publish(String workspace, String kind, String? id, String value);
  Future<void> reserve(String workspace, String id, String? cancel);

  /// What the signed-in person may buy for the class [session] of [workspace]; refused when it is not open to them.
  Future<ClassBuyOffer> offer(String workspace, String session);

  /// Buys the pass [product] (null: none, for a class booked directly) for a place in [session] under [requestId]:
  /// a free class, or one a held pass pays for, is booked; otherwise the place is held while the invoice is paid.
  /// The same [requestId] answers the same. [buyer] is who the invoice names, as a person who is no member confirmed it;
  /// a member's own profile names them and none is sent. [monthly] says that the person read that [product] is asked every
  /// month: without it the server sells a membership for one month.
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer, bool monthly = false});

  /// Releases the person's held place of [purchase] before it is paid; answers the purchase as it now stands.
  Future<ClassPurchase> release(String workspace, String purchase);
}

/// The class directory on the server: one call per command, each answered as the server decides it.
class HostedClassDirectory implements ClassDirectory {
  HostedClassDirectory(this.client, this.workspace);

  final SupabaseClient client;
  final String? workspace;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => classFeedFromJson(await client.rpc<Object?>(
    'class_feed_v1',
    params: {'p_workspace': workspace, 'p_offset': offset, 'p_booking': booking},
  ));

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {
    await client.rpc<void>('class_publish_v1', params: {
      'p_workspace': workspace, 'p_kind': kind, 'p_id': id, 'p_value': value,
    });
  }

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {
    await client.rpc<String>('class_reserve_v1', params: {
      'p_workspace': workspace, 'p_id': id, 'p_cancel': cancel,
    });
  }

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async => classBuyOfferFromJson(await client.rpc<Object?>(
    'class_buy_offer_v1',
    params: {'p_workspace': workspace, 'p_session': session},
  ));

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
          {required String requestId, PersonalInfo? buyer, bool monthly = false}) async =>
      classBuyOutcomeFromJson(await client.rpc<Object?>('class_buy_v1', params: {
        'p_workspace': workspace, 'p_request_id': requestId, 'p_session': session, 'p_product': product,
        // named only when there is one, so a member's purchase also works on a server of the release before
        if (buyer != null) 'p_buyer': buyer.toDb(),
        if (monthly) 'p_monthly': true,
      }));

  @override
  Future<ClassPurchase> release(String workspace, String purchase) async => classPurchaseFromJson(
    await client.rpc<Object?>('class_buy_cancel_v1', params: {'p_workspace': workspace, 'p_purchase': purchase}),
  );
}
