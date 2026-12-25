// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- the guests of a meeting being set: each a chip the organiser can take away, and a search of the people they
// may invite (people they share a business with who allow it; me_meeting_invitable_v1), at most fifty guests.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/debouncer.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/me_meeting.dart';
import '../providers/me_calendar_providers.dart';

/// The key the guests' problem is shown under.
const meMeetingGuestsField = 'guests';

/// The guests chosen, and the button that adds more.
class MeMeetingGuests extends ConsumerWidget {
  const MeMeetingGuests({super.key, required this.guests, required this.onChanged});

  final List<MeMeetingPerson> guests;
  final ValueChanged<List<MeMeetingPerson>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final problem = FormErrorsScope.maybeOf(context)?.errors[meMeetingGuestsField];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.meMeetingGuests, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final g in guests)
              InputChip(
                key: ValueKey('me-meeting-guest-${g.id}'),
                // #5223 -- two guests of one name keep what tells them apart on their chips
                label: Text(meMeetingPersonLabel(g, among: guests)),
                tooltip: g.spaces.isEmpty ? null : g.spaces.join(', '),
                onDeleted: () => onChanged([for (final o in guests) if (o.id != g.id) o]),
              ),
          ],
        ),
        if (problem != null)
          Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        TextButton.icon(
          key: const ValueKey('me-meeting-add-guests'),
          icon: const Icon(Icons.person_add_alt_outlined),
          label: Text(l10n.meMeetingAddGuests),
          onPressed: guests.length >= meMeetingMaxGuests
              ? null
              : () async {
                  final picked = await showAppSheet<MeMeetingPerson>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => MeMeetingGuestSearch(chosen: {for (final g in guests) g.id}),
                  );
                  if (picked != null) onChanged([...guests, picked]);
                },
        ),
      ],
    );
  }
}

/// The people the organiser may invite, searched by name; a tap picks one.
@visibleForTesting
class MeMeetingGuestSearch extends ConsumerStatefulWidget {
  const MeMeetingGuestSearch({super.key, required this.chosen});

  /// Those already invited: not offered again.
  final Set<String> chosen;

  @override
  ConsumerState<MeMeetingGuestSearch> createState() => _MeMeetingGuestSearchState();
}

class _MeMeetingGuestSearchState extends ConsumerState<MeMeetingGuestSearch> {
  final _query = TextEditingController();
  late Future<List<MeMeetingPerson>> _people = _read();
  final _wait = Debouncer();

  Future<List<MeMeetingPerson>> _read() => ref.read(meMeetingCommandsProvider).invitable(_query.text);

  @override
  void dispose() {
    _wait.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeSheet(
      title: l10n.meMeetingAddGuests,
      closeKey: const ValueKey('me-meeting-guest-search-close'),
      fills: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
            child: AppTextField(
              key: const ValueKey('me-meeting-guest-query'),
              controller: _query,
              label: l10n.meMeetingGuestSearch,
              autofocus: true,
              onChanged: (_) {
                _wait.run(() {
                  // #5223 -- a block, not an arrow: the arrow returned the read's future to setState, refused
                  if (mounted) setState(() { _people = _read(); });
                });
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<MeMeetingPerson>>(
              future: _people,
              builder: (context, read) {
                if (read.error case final error?) {
                  return ListView(
                    children: [ReadFailureBanner(error: error, onRetry: () => setState(() { _people = _read(); }))],
                  );
                }
                if (read.connectionState != ConnectionState.done) return const LoadingView();
                final people = [for (final p in read.data ?? const <MeMeetingPerson>[]) if (!widget.chosen.contains(p.id)) p];
                if (people.isEmpty) {
                  return MeNothing(
                    key: const ValueKey('me-meeting-no-one'),
                    icon: Icons.person_search_outlined,
                    text: l10n.meMeetingNoOneToInvite,
                  );
                }
                return ListView(
                  children: [
                    for (final p in people)
                      MeEntry(
                        key: ValueKey('me-meeting-invite-${p.id}'),
                        title: p.name,
                        face: MeFace.person(p.name),
                        // #5223 -- the businesses shared with them: two namesakes are told apart, seen and read out
                        lines: [if (p.spaces.isNotEmpty) Text(p.spaces.join(', '))],
                        onTap: () => Navigator.of(context).pop(p),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// #5223 -- a guest's name, with the first business shared with them when another of [among] bears the same name.
@visibleForTesting
String meMeetingPersonLabel(MeMeetingPerson person, {required List<MeMeetingPerson> among}) {
  final namesake = among.any((o) => o.id != person.id && o.name == person.name);
  return namesake && person.spaces.isNotEmpty ? '${person.name} · ${person.spaces.first}' : person.name;
}
