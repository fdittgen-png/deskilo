// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is told which businesses a server lists for the person. Composed in lib/app, so the list knows none of the features
// that keep something of a business on the device.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace.dart';

/// Takes the complete list one server has answered with. It is called with an answer only, never for a failed read.
typedef BusinessesListed = void Function(List<Workspace> listed);

/// Prepares one read of the list of the server [server], before it is asked. [account] says who is signed in to that server,
/// now and when the answer is there.
typedef BusinessListing = BusinessesListed Function(String server, String? Function() account);

/// The [BusinessListing] of the app; null where nobody asks.
final businessListingProvider = Provider<BusinessListing?>((_) => null, name: 'businessListingProvider');

/// Reads the list of one server with [read] and tells [listing] the answer; a read that fails tells nothing.
Future<List<Workspace>> readListed(
  BusinessListing? listing,
  Future<List<Workspace>> Function() read, {
  required String server,
  required String? Function() account,
}) async {
  final answered = listing?.call(server, account);
  final listed = await read();
  answered?.call(listed);
  return listed;
}
