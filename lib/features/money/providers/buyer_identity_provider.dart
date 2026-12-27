// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address and the VAT number of a member billed from its own identity, for
// the documents that name it as their buyer.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/jurisdiction/installed_postal_layouts.dart' show addressLineOf;
import 'money_workspace_seam.dart';

/// What the member with this id is billed with: the identity the business keeps for a member without an account, else
/// the profile's, as far as the person may read it. Null when there is none to read. The profile is asked for only where the
/// member has an account, so it is held until the member is known.
final buyerIdentityProvider = FutureProvider.autoDispose.family<({String address, String vatId})?, String>((
  ref,
  memberId,
) => readToEnd(ref, () async {
  final member = (await ref.watch(workspaceMembersProvider.future)).withJoined.where((m) => m.id == memberId).firstOrNull;
  if (member == null) return null;
  var identity = member.managedIdentity;
  if (member.userId.isNotEmpty) {
    final profile = await ref.watch(memberProfileOnceProvider(memberId).future);
    if (profile == null) return null;
    identity = profile.identity;
  }
  return (
    address: addressLineOf(
      street: identity.street,
      postalCode: identity.postalCode,
      city: identity.city,
      country: identity.countryCode,
      region: identity.subdivision,
    ),
    vatId: identity.vatId.trim(),
  );
}), retry: (_, _) => null, name: 'buyerIdentityProvider');
