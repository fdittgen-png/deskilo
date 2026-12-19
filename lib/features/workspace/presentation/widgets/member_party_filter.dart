// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members' parties on the page: each entry that is not a person says what
// it is (a device, a company), and the members' tables filter by party with
// their chips.
import '../../../../core/ui/kit/records_table_model.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/member.dart';
import '../../domain/member_party.dart';

/// The word that names [party] beside a member's name; null for a person, who needs none.
String? memberPartyLabel(AppLocalizations l10n, MemberParty party) => switch (party) {
  MemberParty.person => null,
  MemberParty.device => l10n.memberPartyDevice,
  MemberParty.company => l10n.memberPartyCompany,
};

/// The name of the group of [party], as a filter.
String _partyGroup(AppLocalizations l10n, MemberParty party) => switch (party) {
  MemberParty.person => l10n.membersPartyPeople,
  MemberParty.device => l10n.membersPartyDevices,
  MemberParty.company => l10n.membersPartyCompanies,
};

/// The members table's party chips: people, devices, companies.
List<RecordChip<Member>> memberPartyChips(AppLocalizations l10n) => [
  for (final party in MemberParty.values)
    RecordChip(id: 'party-${party.name}', label: _partyGroup(l10n, party), keeps: (m) => partyOf(m) == party),
];
