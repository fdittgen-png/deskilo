// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 -- what the availability search asks and of whom: the businesses the directory lists when the person
// opens the search, each asked through the anonymous client of the public availability read.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/availability_search.dart';
import '../data/public_availability_client.dart';
import '../domain/public_workspace.dart';

/// Asks one host, anonymously, through its own origin and publishable key. The Demo overrides it.
final availabilityAskProvider = Provider<AvailabilityAsk>((ref) {
  final client = PublicAvailabilityClient();
  return (host, question) => client.read(host.source, host.key, question);
});

/// The businesses the search asks: those the directory listed when the person opened it.
final availabilityHostsProvider =
    NotifierProvider<AvailabilityHosts, List<PublicWorkspace>>(
      AvailabilityHosts.new,
    );

class AvailabilityHosts extends Notifier<List<PublicWorkspace>> {
  @override
  List<PublicWorkspace> build() => const [];

  /// The directory's listing, as the person saw it.
  void listed(List<PublicWorkspace> hosts) => state = List.unmodifiable(hosts);
}
