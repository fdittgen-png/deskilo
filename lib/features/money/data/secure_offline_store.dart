// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/browser/cross_tab_lock.dart';
import '../../../core/storage/device_store.dart';

/// #4373 -- the offline state of one till, kept in the app's existing secure store (the platform key store; on the web it
/// protects data at rest only). It holds prices, a session number and cash sales -- never card data.
///
/// #4960 -- one entry per installation and business: two installations whose businesses share an id never read each other's
/// sales. #4938 -- and per till, so two tills of one business (two sites) never share a queue.
///
/// A state kept before (per installation and business, or per business alone) belongs to the first till that reads it: the
/// read moves it to that till's entry, so a second till never sends the same sales again. The entries of one business take
/// turns, so that move and a compare-and-write are one step each.
class SecureOfflineStore extends SecureDeviceStore {
  SecureOfflineStore(
    super._secrets, {
    required this.workspaceId,
    required this.installation,
    required this.tillId,
    super.lock = underCrossTabLock,
    @visibleForTesting super.turns,
  }) : super(
         entry: 'till.offline.$installation.$workspaceId.$tillId',
         group: 'till.offline.$installation.$workspaceId',
         before: ['till.offline.$installation.$workspaceId', 'till.offline.$workspaceId'],
       );

  final String workspaceId;

  /// The installation's host: what the entry is kept under beside the business.
  final String installation;

  /// The till whose state this is.
  final String tillId;
}
