// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The active workspace choice, split out of workspace_providers.dart (#2562:
// a connected installation's workspace is selected session-only).
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/storage/active_workspace_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/workspace.dart';
import 'workspace_providers.dart';

// #2577: the accounting page's gate, one set, reached through the providers seam.
export '../domain/workspace_permission.dart' show accountingPageRights;

part 'active_workspace_providers.g.dart';

/// The business this session is in. At START-UP the person's DEFAULT profile
/// wins (#322; server-first since #458, so a fresh install lands on it), else
/// the device's memory, kept per account (#1823). From then on the business
/// stays until the person changes it, signs out or loses it: a saved default
/// that changes meanwhile counts at the next start only. Null: no space
/// chosen yet.
@Riverpod(keepAlive: true)
class ActiveWorkspaceId extends _$ActiveWorkspaceId {
  /// The business this session holds, and the connected installation it lives
  /// on (null: this one). It outlives a rebuild, which [state] does not.
  ({String workspaceId, String? source})? _chosen;

  /// The account [_chosen] belongs to.
  String? _account;

  @override
  Future<String?> build() async {
    final (account, store) = (ref.watch(currentAccountIdProvider), ref.watch(activeWorkspaceStoreProvider));
    if (account != _account) {
      _account = account;
      _chosen = null;
    }
    // Followed from the container, not from this provider: [currentWorkspace]
    // reads the list and this choice, and a choice that depended on the list
    // would rebuild the list inside its build when both are read again after a
    // reconnect. Weak: a session that never lists its businesses does not
    // start to here.
    final list = ref.container.listen(myWorkspacesProvider, weak: true, (_, list) {
      if (_isGone(list)) ref.invalidateSelf();
    });
    ref.onDispose(list.close);
    if (_chosen != null) {
      // The list may have changed while this was waiting to be built. Read
      // after the build's own frame, for the reason above.
      await null;
      if (ref.mounted && ref.exists(myWorkspacesProvider) && _isGone(ref.read(myWorkspacesProvider))) _chosen = null;
      if (_chosen case final chosen?) return chosen.workspaceId;
    }

    final String? start;
    final bool settled;
    try {
      final defaultId = await ref.watch(defaultWorkspaceIdProvider.future);
      // Before the sign-in has answered, the default reads as none and only the
      // memory speaks: a first guess, not yet where the session starts.
      settled = ref.mounted && signInAnswered(ref) && !ref.read(defaultWorkspaceIdProvider).isLoading;
      start = defaultId ?? (account == null ? null : await store.read(account));
    } on Object catch (e, st) {
      final chosen = _chosen;
      if (chosen == null) rethrow;
      TraceLogger.instance.warn('workspace', 'saved default not read — choice kept',
          error: e, stackTrace: st);
      return chosen.workspaceId;
    }
    // A choice made while the default was read stands. An answer for an
    // account that has left meanwhile settles nothing for the next one.
    if (settled && start != null && account == _account) _chosen ??= (workspaceId: start, source: null);
    return _chosen?.workspaceId ?? start;
  }

  /// Whether [list] says the person can no longer open the chosen business. A
  /// list being read again, or one that failed, says nothing; a connected
  /// business is never on this installation's list.
  bool _isGone(AsyncValue<List<Workspace>> list) {
    final chosen = _chosen;
    if (chosen == null || chosen.source != null) return false;
    return switch (list) {
      AsyncData(:final value, isLoading: false) => !value.any((w) => w.id == chosen.workspaceId),
      _ => false,
    };
  }

  /// Selects a workspace of this installation for this session only (a tapped
  /// notification, a conversation): the saved default stays.
  void activate(String workspaceId) {
    // #2562 -- a workspace of this installation is never read through a
    // connected installation just because a past selection named one.
    ref.read(selectedWorkspaceHostProvider.notifier).clear();
    _chosen = (workspaceId: workspaceId, source: null);
    state = AsyncData(workspaceId);
  }

  /// #2562 -- the session-only selection of a workspace that lives on the
  /// connected installation [source]: no saved default, no root-side write
  /// (the root server does not know this workspace).
  void activateConnected(String workspaceId, String source) {
    _chosen = (workspaceId: workspaceId, source: source);
    state = AsyncData(workspaceId);
    ref.read(selectedWorkspaceHostProvider.notifier).select(workspaceId, source);
    // #2564 -- entering the SAME space again is no change of selection, so a
    // refusal the connection ended with (the typed ConnectionFailure) would
    // outlive the new connection: a fresh entry reads the space again.
    // Through the container: both depend on this selection, which a ref
    // may not reach back to (#2556: the messenger gives a connected
    // selection back while the space it feeds is shown).
    final container = ref.container;
    if (container.exists(currentWorkspaceProvider) &&
        container.read(currentWorkspaceProvider).hasError) {
      container.invalidate(currentWorkspaceProvider);
    }
    if (container.exists(workspaceContextProvider) &&
        container.read(workspaceContextProvider).hasError) {
      container.invalidate(workspaceContextProvider);
    }
  }

  /// Gives back the business a conversation borrowed the session from, on the
  /// installation [source] it was selected on. Nothing happens once [account],
  /// who lent it, is no longer the one signed in.
  void giveBack(String workspaceId, {required String? account, String? source}) {
    if (!ref.mounted || ref.read(currentAccountIdProvider) != account) return;
    source == null ? activate(workspaceId) : activateConnected(workspaceId, source);
  }

  /// Enters a workspace and saves it as the next start's, on the device and on
  /// the person's profile (#996). The session is in it at once; a save that
  /// fails is traced and never takes the person out of it again.
  Future<void> select(String workspaceId) async {
    final account = ref.read(currentAccountIdProvider);
    activate(workspaceId);
    try {
      if (account != null) await ref.read(activeWorkspaceStoreProvider).write(account, workspaceId);
      // Saved only while it is still this person's choice: another account, or
      // a business chosen meanwhile, has its own default.
      if (!ref.mounted || ref.read(currentAccountIdProvider) != account || _chosen?.workspaceId != workspaceId) return;
      await ref.read(defaultWorkspaceIdProvider.notifier).set(workspaceId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
          'workspace', 'default-workspace write failed — active kept',
          error: e, stackTrace: st);
    }
  }
}
