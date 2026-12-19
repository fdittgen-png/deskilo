// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members' parties on the page: each entry that is not a person says what
// it is (a device, a company), and the list filters by party -- one list, with
// the same choice as chips on the table and above the phone's list.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/filter_chips.dart';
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

/// [members] as a list, with a filter by party above it when more than one party is in it; [row] draws one member,
/// [header] comes first.
class MemberPartyList extends StatefulWidget {
  const MemberPartyList({super.key, required this.members, required this.row, this.header});

  final List<Member> members;
  final Widget Function(Member member) row;
  final Widget? header;

  @override
  State<MemberPartyList> createState() => _MemberPartyListState();
}

class _MemberPartyListState extends State<MemberPartyList> {
  /// The party shown; null shows every member.
  MemberParty? _party;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final present = {for (final m in widget.members) partyOf(m)};
    final party = present.contains(_party) ? _party : null;
    return ListView(
      children: [
        ?widget.header,
        if (present.length > 1)
          Padding(
            padding: AppSpacing.lgAll,
            child: FilterChips<MemberParty?>(
              key: const ValueKey('members-party-filter'),
              options: [
                (value: null, label: l10n.membersPartyAll, key: const ValueKey('members-party-all')),
                for (final p in MemberParty.values)
                  if (present.contains(p))
                    (value: p, label: _partyGroup(l10n, p), key: ValueKey('members-party-${p.name}')),
              ],
              selected: party,
              onSelected: (p) => setState(() => _party = p),
            ),
          ),
        for (final m in widget.members)
          if (party == null || partyOf(m) == party) widget.row(m),
      ],
    );
  }
}
