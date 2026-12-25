// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/me_kit/me_card.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/account_rows_from_json.dart';
import '../../domain/messenger.dart';
import '../../providers/directory_providers.dart';
import '../../providers/messenger_providers.dart';
import '../directory_pages.dart';
import 'context_thread_screen.dart';
import 'refusal_text.dart';

/// A new group of people (0384): a name, then whoever can be found. Who may
/// be put in a group is each person's own choice — the server refuses anyone
/// who did not make themselves reachable by you.
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupState();
}

class _CreateGroupState extends ConsumerState<CreateGroupScreen> {
  final _title = TextEditingController();
  final _search = TextEditingController();
  final _people = <String, String>{};
  String _query = '';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    String? id;
    final ok = await runMessenger(
      context,
      message: 'create group failed',
      errorText: l10n.portalActionFailed,
      action: () async => id = await ref
          .read(messengerActionsProvider())
          .createGroup(_title.text, _people.keys.toList()),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final created = id;
    if (!ok || created == null) return;
    ref.invalidate(messengerInboxProvider);
    await contextThreadPage.replace<void>(
      context,
      ContextThreadScreen(
        kind: MessageContextKind.accountGroup,
        contextId: created,
        title: _title.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    final results = _query.isEmpty
        ? const AsyncData<List<AccountPersonRow>>([])
        : ref.watch(accountContactsProvider(_query));
    final ready = _title.text.trim().isNotEmpty && _people.isNotEmpty && !_busy;
    return MePage(
      key: const ValueKey('create-group'),
      title: l10n.meGroupAdd,
      face: const MeFace.group(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s6),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
              child: MeCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('create-group-name'),
                      controller: _title,
                      maxLength: TextLimits.conversationGroupTitle,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: l10n.groupRenameTitle),
                    ),
                    const SizedBox(height: MeSpace.s2),
                    MeCardLabel(l10n.groupPeople),
                    const SizedBox(height: MeSpace.s2),
                    if (_people.isEmpty)
                      Text(l10n.groupNeedsPeople, style: text.bodySmall?.copyWith(color: t.secondaryText))
                    else
                      Wrap(
                        spacing: MeSpace.s2,
                        runSpacing: MeSpace.s1,
                        children: [
                          for (final e in _people.entries)
                            InputChip(
                              key: ValueKey('create-group-chip-${e.key}'),
                              label: Text(e.value),
                              onDeleted: () => setState(() => _people.remove(e.key)),
                            ),
                        ],
                      ),
                    const SizedBox(height: MeSpace.s4),
                    TextField(
                      key: const ValueKey('create-group-search'),
                      controller: _search,
                      decoration: InputDecoration(
                        labelText: l10n.groupPickPeople,
                        suffixIcon: IconButton(
                          key: const ValueKey('create-group-go'),
                          tooltip: l10n.portalFindPeople,
                          icon: const Icon(Icons.search_rounded),
                          onPressed: () => setState(() => _query = _search.text.trim()),
                        ),
                      ),
                      onSubmitted: (v) => setState(() => _query = v.trim()),
                    ),
                    for (final p in results.value ?? const <AccountPersonRow>[])
                      if (!_people.containsKey(p.id))
                        MeEntry(
                          key: ValueKey('create-group-person-${p.id}'),
                          face: MeFace.person(p.name),
                          title: p.name,
                          corner: Icon(Icons.person_add_alt_outlined, size: MeSpace.s5, color: t.accent),
                          onTap: () => setState(() => _people[p.id] = p.name),
                        ),
                    const SizedBox(height: MeSpace.s6),
                    FilledButton(
                      key: const ValueKey('create-group-submit'),
                      onPressed: ready ? _create : null,
                      child: Text(l10n.groupCreate),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
