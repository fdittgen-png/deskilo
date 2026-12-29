// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/money/domain/counterpart.dart';
import '../../features/money/domain/party_link.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/link_limit_notice_providers.dart';

/// The links of the Demo whose notice about the limit nobody confirmed, from the two lists its link pages read.
Future<List<LinkLimitNotice>> demoLinkLimitNotices(Ref ref, ({String workspaceId, CounterpartSide side}) key) async =>
    switch (key.side) {
      CounterpartSide.buyer => [
        for (final l in await ref.watch(partyLinksProvider((key.workspaceId, PartyLinkKind.supplier)).future))
          if (l.autoAccept?.notice ?? false) (linkId: l.id, subjectId: l.subjectId, business: l.business),
      ],
      CounterpartSide.seller => [
        for (final l in await ref.watch(billingPartyLinksProvider(key.workspaceId).future))
          if (l.autoAccept?.notice ?? false) (linkId: l.id, subjectId: l.subjectId, business: l.business),
      ],
    };
