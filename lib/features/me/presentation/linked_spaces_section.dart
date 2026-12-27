// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — my places on the other servers this account is linked to, under
// each server's name.
//
// Reading them uses each server's own linked session. #2562 -- OPENING one
// uses it too: the member's workspaces there are read through that
// installation's pinned client, then the selection names the workspace and
// its source, so the space runs on its own installation and the root
// client is never its fallback. A refusal says why, keeps the person where
// they are and changes nothing.
//
// #2562 C1b -- when that server's sign-in has ended, the person continues
// with the identity they already have ("Continue with Deskilo"): that
// server's own sign-in, its verified binding, the new session adopted into
// the connection pool, then the space is entered once more. No second
// registration, and this app's own session is never touched.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/space_entry.dart';
import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connection_outcome.dart';
import '../../../core/backend/secondary_federation.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/server_label.dart';
import '../../directory/presentation/connect_with_identity_sheet.dart';
import '../../directory/presentation/connection_outcome_text.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/connected_space_providers.dart';
import '../domain/my_spaces.dart';
import '../domain/space_pairs.dart';
import '../providers/me_providers.dart';

class LinkedSpacesSection extends ConsumerWidget {
  const LinkedSpacesSection({super.key, this.servers, this.beside = false});

  /// The servers with what is shown of each; all of them, with all they hold, where none is given.
  final List<LinkedServerSpaces>? servers;

  /// Whether the places of a server stand in columns where there is room for two, as the person's own do.
  final bool beside;

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    LinkedServerSpaces server,
    LinkedSpace space,
  ) async {
    final l10n = context.l10n;
    final label = serverLabel(l10n, server.source);
    final go = await showAppSheet<bool>(
      context: context,
      builder: (sheetContext) => MeSheet(
        title: space.name,
        about: Text(label),
        button: FilledButton.icon(
          key: const ValueKey('linked-space-open'),
          icon: const Icon(Icons.swap_horiz),
          label: Text(l10n.meLinkedOpen(label)),
          onPressed: () => Navigator.of(sheetContext).pop(true),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
          child: Text(l10n.meLinkedOpenBody(label)),
        ),
      ),
    );
    if (go != true || !context.mounted) return;
    await _enter(context, ref, server, space, offerSignIn: true);
  }

  Future<void> _enter(
    BuildContext context,
    WidgetRef ref,
    LinkedServerSpaces server,
    LinkedSpace space, {
    required bool offerSignIn,
  }) async {
    final l10n = context.l10n;
    final page = AppSnack.pageOf(context);
    try {
      final entered = await ref
          .read(connectedSpaceEntryProvider.notifier)
          .enter(server.source, space.id);
      // Null: a newer entry superseded this one; it selects, this does not.
      if (entered == null || !context.mounted) return;
      await enterSpace(context, ref, entered, connected: true);
    } on ConnectionFailure catch (failure, st) {
      TraceLogger.instance.warn('me', 'linked space not opened',
          error: failure, stackTrace: st);
      final signIn = offerSignIn &&
          connectionRecovery(failure.reason) == ConnectionRecovery.signIn;
      if (!page.mounted) return;
      AppSnack.error(
        page,
        connectionFailureText(l10n, failure),
        wayOut: signIn
            ? RefusalAction.run(
                l10n.identityConnectContinue,
                () => _signInAgain(context, ref, server, space),
              )
            : null,
      );
    }
  }

  /// That server's own sign-in with the person's identity; once its session
  /// is adopted, the space is entered again (once: a second refusal is only
  /// said, never another browser).
  Future<void> _signInAgain(
    BuildContext context,
    WidgetRef ref,
    LinkedServerSpaces server,
    LinkedSpace space,
  ) async {
    if (!context.mounted) return;
    final connected = await ConnectWithIdentitySheet.show(
      context,
      SecondaryConnectIntent(
        target: BackendEndpoint(server.source, server.key),
        workspaceId: space.id,
        action: SecondaryConnectAction.enter,
      ),
    );
    if (!connected || !context.mounted) return;
    ref.invalidate(connectionHealthProvider(server.source));
    await _enter(context, ref, server, space, offerSignIn: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = servers ?? ref.watch(linkedServerSpacesProvider).value ?? const []; // empty-ok: a server that did not answer says so
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final server in shown) ..._server(context, ref, server),
      ],
    );
  }

  List<Widget> _server(
    BuildContext context,
    WidgetRef ref,
    LinkedServerSpaces server,
  ) {
    final l10n = context.l10n;
    final host = serverHost(server.source);
    final label = serverLabel(l10n, server.source);
    final places = [
      for (final sides in pairSides(server.spaces))
        _LinkedPlace(
          host: host,
          sides: sides,
          onOpen: (side) => unawaited(_open(context, ref, server, side)),
        ),
    ];
    return [
      MeHeading(label),
      if (server.unavailable)
        MeNotice(
          key: ValueKey('linked-unavailable-$host'),
          text: l10n.meLinkedUnavailable(label),
          action: l10n.commonRetry,
          onAction: () => ref.invalidate(linkedServerSpacesProvider),
        ),
      if (beside) MeColumns(least: MeColumns.wide, children: places) else ...places,
    ];
  }
}

/// A place on another server: [sides] are the business and, where it has one, its test side.
class _LinkedPlace extends StatelessWidget {
  const _LinkedPlace({required this.host, required this.sides, required this.onOpen});

  final String host;
  final List<LinkedSpace> sides;
  final ValueChanged<LinkedSpace> onOpen;

  static bool _isOpen(LinkedSpace side) => side.standing == MySpaceStanding.member;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, main = sides.first, hue = MeTokens.of(context).sourceHueOf('$host:${main.id}');
    Key keyOf(LinkedSpace side) => ValueKey('linked-space-$host-${side.id}');
    return MeEntry(
      key: ValueKey('linked-place-$host-${main.id}'),
      title: main.name,
      hue: hue,
      face: BusinessFace(id: '$host:${main.id}', name: main.name, here: false),
      standing: switch (main.standing) {
        MySpaceStanding.member => MeStanding.settled,
        MySpaceStanding.pending => MeStanding.waiting,
        MySpaceStanding.left => MeStanding.past,
      },
      lines: [
        Text(
          [
            switch (main.standing) {
              MySpaceStanding.member when main.isOwner => l10n.memberRoleOwner,
              MySpaceStanding.member when main.isAdmin => l10n.memberRoleAdmin,
              MySpaceStanding.member => l10n.mePlaceMember,
              MySpaceStanding.pending => l10n.mePlaceRequestSent,
              MySpaceStanding.left => l10n.memberStatusExited,
            },
            if (main.env.isDevelopment) l10n.mySpacesTestSpace,
          ].join(' · '),
        ),
        for (final side in sides.skip(1))
          if (_isOpen(side)) MeLineAct(l10n.mySpacesOpenTest, key: keyOf(side), onPressed: () => onOpen(side)),
      ],
      button: _isOpen(main)
          ? FilledButton.tonal(
              key: keyOf(main),
              onPressed: () => onOpen(main),
              child: Text(main.env.isDevelopment ? l10n.mySpacesOpenTest : l10n.mySpacesOpen),
            )
          : null,
      buttonOpens: true,
      onTap: _isOpen(main) ? () => onOpen(main) : null,
    );
  }
}
