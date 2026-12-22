// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address and the VAT number of a member billed from its own identity, for
// the documents that name it as their buyer.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/jurisdiction/installed_postal_layouts.dart' show addressLineOf;
import 'money_workspace_seam.dart';

/// What the member with this id is billed with: the identity the business keeps for a member without an account, else
/// the profile's, as far as the person may read it. Null when there is none to read.
final buyerIdentityProvider = FutureProvider.autoDispose.family<({String address, String vatId})?, String>((
  ref,
  memberId,
) async {
  final member = (await ref.watch(workspaceMembersProvider.future)).where((m) => m.id == memberId).firstOrNull;
  if (member == null) return null;
  var identity = member.managedIdentity;
  if (member.userId.isNotEmpty) {
    // read once: the profiles refresh themselves for the online dots, which a document has no use for
    final profiles = ref.listen(memberProfilesProvider.future, (_, _) {});
    final profile = (await profiles.read())[member.userId];
    profiles.close();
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
}, retry: (_, _) => null);
