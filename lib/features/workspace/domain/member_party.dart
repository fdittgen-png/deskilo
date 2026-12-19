// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who a membership stands for: a person, a device signed in as a kiosk, or a
// company an administrator runs as a managed profile. The members page lists
// them in one list and names each one by its party, so a wall tablet or a
// business customer is never read as a person.
import '../../../core/parties/customer_capacity.dart';
import 'member.dart';

/// The kind of party a membership stands for.
enum MemberParty { person, device, company }

/// The party [member] stands for: a kiosk is a device; a managed profile that
/// names no person, only a company or the business capacity, is a company;
/// everyone else is a person.
MemberParty partyOf(Member member) {
  if (member.isKiosk) return MemberParty.device;
  final identity = member.managedIdentity;
  final namesNoPerson = identity.firstName.trim().isEmpty && identity.lastName.trim().isEmpty;
  final business =
      identity.company.trim().isNotEmpty ||
      CustomerCapacity.fromWire(member.customerCapacity) == CustomerCapacity.business;
  return member.isManaged && namesNoPerson && business ? MemberParty.company : MemberParty.person;
}
