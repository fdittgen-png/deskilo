// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/counterpart.dart';
import '../domain/party_link.dart';
import 'billing_customer_providers.dart';

/// A link whose changes ask since the limit came: its id, the supplier or the customer it stands on, and the business.
typedef LinkLimitNotice = ({String linkId, String subjectId, String business});

/// The links of one side of a business whose notice about the limit nobody confirmed, where its server gives no figures of What
/// needs you. Such a server knows no limit either, so there is nothing to ask it for; the Demo gives its own.
final linkLimitNoticesProvider = FutureProvider.autoDispose
    .family<List<LinkLimitNotice>, ({String workspaceId, CounterpartSide side})>(
      (ref, key) async => const [],
      retry: (_, _) => null,
      name: 'linkLimitNoticesProvider',
    );

/// The same from the two lists the link pages read, for the Demo, whose lists cost no request.
Future<List<LinkLimitNotice>> linkLimitNoticesOfLists(Ref ref, ({String workspaceId, CounterpartSide side}) key) {
  // the notice of one link, or none where it is off or confirmed.
  List<LinkLimitNotice> noticeOf(LinkAutoAccept? auto, String linkId, String subjectId, String business) => [
    if (auto?.notice ?? false) (linkId: linkId, subjectId: subjectId, business: business),
  ];
  return switch (key.side) {
    CounterpartSide.buyer => ref
        .watch(partyLinksProvider((key.workspaceId, PartyLinkKind.supplier)).future)
        .then((links) => [for (final l in links) ...noticeOf(l.autoAccept, l.id, l.subjectId, l.business)]),
    CounterpartSide.seller => ref
        .watch(billingPartyLinksProvider(key.workspaceId).future)
        .then((links) => [for (final l in links) ...noticeOf(l.autoAccept, l.id, l.subjectId, l.business)]),
  };
}
