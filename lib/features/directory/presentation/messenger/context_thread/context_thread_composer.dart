// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Local conversations carry references: the shared composer (text, the attach menu for reservations, spaces and
// documents, send) plus, for someone in several workspaces, the choice of which workspace the references speak
// about -- a workspace lent to the thread and given back when it closes. An announcement-only group says that
// only its admins post. #4746 -- apart from the context thread's state.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/backend/context_client_providers.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../workspace/presentation/widgets/member_note_composer.dart';
import '../../../../workspace/providers/workspace_providers.dart';
import '../../../domain/messenger.dart';
import '../../../providers/inbox_marks.dart';
import '../../../providers/message_marks_providers.dart';
import '../context_thread_parts.dart';
import 'context_thread_rules.dart';

class ContextThreadComposer extends ConsumerStatefulWidget {
  const ContextThreadComposer({
    super.key,
    required this.thread,
    required this.selfId,
    required this.body,
    required this.seed,
    required this.onSend,
  });

  /// The conversation: its kind, its id ('' before the first message) and, for an account conversation, the
  /// other person.
  final ({MessageContextKind kind, String contextId, String? peer}) thread;

  /// My account: never offered as a mention.
  final String? selfId;

  /// The thread's text, which the composer writes as it is typed.
  final TextEditingController body;

  /// The composer's seed and its generation: a send that settles gives the composer the draft as it is then.
  final ({String text, int gen}) seed;

  /// Sends [body]'s text.
  final Future<void> Function() onSend;

  @override
  ConsumerState<ContextThreadComposer> createState() => _ContextThreadComposerState();
}

class _ContextThreadComposerState extends ConsumerState<ContextThreadComposer> {
  /// The business the session was in before a reference chose another one, who was in it, and the connected
  /// installation it lives on. Null until one is chosen.
  ({String? account, String workspaceId, String? host})? _loan;
  bool _autoChosen = false;

  late final ActiveWorkspaceId _activeNotifier = ref.read(activeWorkspaceIdProvider.notifier);

  bool get _isGroup => widget.thread.kind == MessageContextKind.accountGroup;

  @override
  void initState() {
    super.initState();
    _activeNotifier;
  }

  @override
  void dispose() {
    // The workspace chosen for references is only lent to this thread.
    if (_loan case final loan?) {
      final notifier = _activeNotifier;
      unawaited(Future.microtask(
          () => notifier.giveBack(loan.workspaceId, account: loan.account, source: loan.host)));
    }
    super.dispose();
  }

  /// References (a reservation, a space, an invoice…) belong to a workspace: when I belong to several, I choose
  /// which one the picker and the links speak about. For this thread only: the saved default stays.
  Future<void> _chooseWorkspace(String id) async {
    final account = ref.read(currentAccountIdProvider);
    final before = await ref.read(activeWorkspaceIdProvider.future);
    // Nothing is lent to a thread that closed, or to another account, meanwhile.
    if (!mounted || ref.read(currentAccountIdProvider) != account) return;
    final host = ref.read(selectedWorkspaceHostProvider);
    if (before != null) {
      _loan ??= (account: account, workspaceId: before, host: host?.workspaceId == before ? host?.source : null);
    }
    // The composer watches the active workspace: it rebuilds on its own.
    _activeNotifier.activate(id);
  }

  /// A group's other members, who can be mentioned.
  List<({String id, String name})> _mentions() => [
    if (_isGroup && widget.thread.contextId.isNotEmpty)
      for (final m in ref.watch(accountGroupMembersProvider(widget.thread.contextId)).value ?? const <Never>[])
        if (m.userId != widget.selfId && m.name.isNotEmpty) (id: m.userId, name: m.name),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:kind, :contextId, :peer) = widget.thread;
    final mine = ref.watch(myWorkspacesProvider).value ?? const [];
    final active = ref.watch(activeWorkspaceIdProvider).value;
    final shared = _isGroup
        ? (ref.watch(groupSharedWorkspacesProvider(contextId)).value ?? const [])
        : peer == null || kind.isInquiry
            ? const <({String id, String name})>[]
            : (ref.watch(sharedWorkspacesProvider(peer)).value ?? const []);
    // An announcement-only group: only admins post.
    final groupInfo = _isGroup && contextId.isNotEmpty ? ref.watch(accountGroupInfoProvider(contextId)).value : null;
    if (groupInfo != null && groupInfo.announceOnly && !groupInfo.iAmAdmin) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: kComposerRoom,
          child: Text(
            l10n.groupPostingClosed,
            key: const ValueKey('group-posting-closed'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    final workspaces = referenceWorkspaces(mine, shared: {for (final w in shared) w.id}, idOf: (w) => w.id);
    final canRef = workspaces.isNotEmpty;
    // The references speak about a workspace both belong to: when the selected one is not among them, take the
    // first.
    if (canRef && !workspaces.any((w) => w.id == active) && !_autoChosen) {
      _autoChosen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_chooseWorkspace(workspaces.first.id));
      });
    }
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (workspaces.length > 1)
            ThreadRefsWorkspacePicker(
              workspaces: workspaces,
              active: active,
              onChoose: (id) => unawaited(_chooseWorkspace(id)),
            ),
          Padding(padding: kComposerRoom, child: KeyedSubtree(key: ValueKey(widget.seed.gen), child: MemberNoteComposer(
            key: const ValueKey('context-composer'),
            compact: true,
            autofocus: false,
            referencesAllowed: canRef,
            mentionCandidates: _mentions(),
            mentionTokens: ref.watch(messageMentionsOnProvider),
            referencesHint: l10n.threadNoRefs,
            seedBody: widget.seed.text,
            onChanged: (text) => widget.body.text = text,
            onSend: (body) async {
              widget.body.text = body;
              await widget.onSend();
              return widget.body.text.isEmpty;
            },
          ))),
        ],
      ),
    );
  }
}
