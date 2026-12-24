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
