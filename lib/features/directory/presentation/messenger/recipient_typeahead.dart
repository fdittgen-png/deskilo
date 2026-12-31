// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/offer_autocomplete.dart';
import '../../domain/messenger.dart';
import '../../domain/recipient_search.dart';
import '../../providers/directory_providers.dart';
import '../../providers/messenger_providers.dart';
import '../../providers/personal_directory_providers.dart';
import 'open_inbox_entry.dart';

/// #2472 — the new-discussion search suggests as I type, from the first
/// letter: the people I can write to on every server and my groups,
/// ranked prefix first (first or last name), then names that only contain
/// what I typed, accent- and case-insensitive. Up / Down move, Enter or a
/// tap opens the conversation, Esc closes the list. The suggestions come
/// from the directory already loaded (the personal home's
/// my_personal_message_directory_v1 pages, or, on a home without it,
/// my_reachable_people), so no keystroke asks a server; Enter with nothing
/// suggested runs the full search ([onSearch]) for people I share no
/// workspace with.
class RecipientTypeahead extends ConsumerStatefulWidget {
  const RecipientTypeahead({
    super.key,
    required this.controller,
    required this.servers,
    required this.onOpen,
    required this.onSearch,
    this.self,
    this.onOpenGroup,
  });

  final TextEditingController controller;

  /// Server origin to its host label; '' is this server.
  final Map<String, String> servers;
  final String? self;
  final void Function(String source, String id, String name) onOpen;
  final ValueChanged<String> onSearch;

  /// Opens a group somewhere else than its own page (the messenger's pane).
  final ValueChanged<InboxEntry>? onOpenGroup;

  @override
  ConsumerState<RecipientTypeahead> createState() => _TypeaheadState();
}

class _TypeaheadState extends ConsumerState<RecipientTypeahead> {
  final _focus = FocusNode();
  List<Recipient> _all = const [];

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  List<Recipient> _load() {
    // #2472 (P) — the personal home's directory when it answers; the
    // per-server directory only when the home lacks the reader.
    final personal = ref.watch(personalDirectoryControllerProvider);
    if (personal case AsyncData(:final value)) {
      return [
        ...personalRecipients(value, unnamed: context.l10n.meRefUnnamed),
        for (final g in value.groups) Recipient.group(personalGroupEntry(g)),
      ];
    }
    if (!personalDirectoryUnsupported(personal.error)) return const [];
    final bySource = {
      for (final source in widget.servers.keys)
        source:
            ref.watch(reachablePeopleProvider(source: source)).value ??
            const [],
    };
    final entries = ref.watch(messengerInboxProvider).value?.entries ?? const [];
    return [
      ...recipientsOf(bySource, hostOf: widget.servers, self: widget.self),
      for (final e in entries)
        if (e.kind == MessageContextKind.accountGroup) Recipient.group(e),
    ];
  }

  void _select(Recipient r) {
    widget.controller.clear();
    final group = r.group;
    final openGroup = widget.onOpenGroup;
    if (group != null && openGroup != null) {
      openGroup(group);
    } else if (group != null) {
      unawaited(openInboxEntry(context, ref, group));
    } else {
      widget.onOpen(r.source, r.id, r.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    _all = _load();
    return OfferAutocomplete<Recipient>(
      key: const ValueKey('recipient-typeahead'),
      textEditingController: widget.controller,
      focusNode: _focus,
      displayStringForOption: (r) => r.name,
      optionsBuilder: (value) => suggestRecipients(_all, value.text),
      onSelected: _select,
      fieldViewBuilder: (context, controller, focus, onFieldSubmitted) =>
          TextField(
            key: const ValueKey('account-messenger-portal-find-people-2'),
            controller: controller,
            focusNode: focus,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: l.portalFindPeople,
              hintText: l.portalRecipientHint,
              suffixIcon: IconButton(
                key: const ValueKey('account-messenger-portal-find-people'),
                tooltip: l.portalFindPeople,
                icon: const Icon(Icons.search),
                onPressed: () => widget.onSearch(controller.text.trim()),
              ),
            ),
            onSubmitted: (value) {
              if (suggestRecipients(_all, value).isEmpty) {
                widget.onSearch(value.trim());
              } else {
                onFieldSubmitted();
              }
            },
          ),
      optionsViewBuilder: (context, onSelected, options) => _Suggestions(
        key: const ValueKey('recipient-suggestion-list'),
        options: options.toList(),
        onSelected: onSelected,
      ),
    );
  }
}

/// The list under the field; the highlighted row follows Up / Down.
class _Suggestions extends StatelessWidget {
  const _Suggestions({
    super.key,
    required this.options,
    required this.onSelected,
  });
  final List<Recipient> options;
  final AutocompleteOnSelected<Recipient> onSelected;

  @override
  Widget build(BuildContext context) {
    final highlighted = AutocompleteHighlightedOption.of(context), t = MeTokens.of(context);
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Material(
        key: const ValueKey('recipient-suggestions'),
        elevation: 4,
        color: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: MeRadius.controlAll,
          side: BorderSide(color: t.decorativeBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: MeSpace.s1),
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (context, i) => Builder(
              builder: (context) {
                if (i == highlighted) _keepVisible(context);
                return _row(context, options[i], i == highlighted);
              },
            ),
          ),
        ),
      ),
    );
  }

  // Up / Down past the visible rows scrolls the highlighted one in.
  void _keepVisible(BuildContext context) =>
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Scrollable.ensureVisible(context, alignment: 0.5);
      });

  Widget _row(BuildContext context, Recipient r, bool selected) {
    final l = context.l10n;
    final detail = r.isGroup ? l.taxRefGroup : r.workspaces.join(', ');
    return MergeSemantics(
      child: Semantics(
        label: l.portalWriteTo(r.name),
        child: MeEntry(
          key: ValueKey('recipient-suggestion-${r.key}'),
          open: selected,
          face: r.isGroup ? const MeFace.group() : MeFace.person(r.name),
          title: r.name,
          lines: [if (detail.isNotEmpty) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis)],
          onTap: () => onSelected(r),
        ),
      ),
    );
  }
}
