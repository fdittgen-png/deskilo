// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What other features keep of a person that an erasure removes or leaves with the business. Composed in lib/app, so the
// profile imports none of them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/rights_request.dart';

/// The stores of one business beside the ones the server's preview names, for the reader's own membership.
typedef ErasureBeside = Future<ErasurePreview> Function(WidgetRef ref, String workspaceId);

/// Null where no feature keeps anything beside the server's preview.
final erasureBesideProvider = Provider<ErasureBeside?>((_) => null, name: 'erasureBesideProvider');

/// Takes out what the features keep on this device of the person's work in one business. It is prepared for the account that
/// is signed in and runs without asking anything more: the page may be closed by the time the server has erased.
typedef ErasureOnDevice = Future<void> Function();

/// The [ErasureOnDevice] of a business; null where no feature keeps anything on the device.
final erasureOnDeviceProvider = Provider.family<ErasureOnDevice?, String>(
  (_, workspaceId) => null,
  name: 'erasureOnDeviceProvider',
);
