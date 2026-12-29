// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/counterpart.dart';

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
