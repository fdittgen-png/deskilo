// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with a WhatsApp group meant for them: go into it, say that they are in, say that its link does not work.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/open_outside.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/whatsapp_group_commands.dart';
import '../../domain/whatsapp_group_refusal.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'whatsapp_group_dialogs.dart';

/// The words of a refusal that is about no field of a form.
String whatsappProblemText(AppLocalizations l10n, WhatsappGroupProblem problem) => switch (problem) {
  WhatsappGroupProblem.name => l10n.whatsappGroupNameInvalid,
  WhatsappGroupProblem.purpose => l10n.whatsappGroupPurposeInvalid,
  WhatsappGroupProblem.link => l10n.whatsappGroupLinkInvalid,
  WhatsappGroupProblem.audience => l10n.whatsappGroupForInvalid,
  WhatsappGroupProblem.unknownGroup => l10n.whatsappGroupGone,
  WhatsappGroupProblem.listChanged => l10n.whatsappGroupListChanged,
  WhatsappGroupProblem.notAllowed => l10n.whatsappGroupNotAllowed,
  WhatsappGroupProblem.other => l10n.whatsappGroupFailed,
};

/// The three things a person does with a group of [workspaceId], each with the words for its end.
class WhatsappGroupActions {
  const WhatsappGroupActions(this.context, this.ref, this.workspaceId);

  final BuildContext context;
  final WidgetRef ref;
  final String workspaceId;

  WhatsappGroupCommands get _commands => ref.read(whatsappGroupCommandsProvider);

  /// Runs [action], says why it was refused, and reads the groups again. True when it went through.
  /// [refusal] words a refusal that is not about a group the person is not given.
  Future<bool> run(String message, Future<void> Function() action, {String Function(WhatsappGroupProblem problem)? refusal}) async {
    final l10n = context.l10n;
    WhatsappGroupProblem? refused;
    final ran = await runGuarded(
      context,
      domain: 'members',
      message: message,
      errorText: l10n.whatsappGroupFailed,
      action: () async {
        try {
          await action();
        } on WhatsappGroupRefused catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'members', message, error: e.problem.name, stackTrace: st);
          refused = e.problem;
        }
      },
    );
    if (!context.mounted) return false;
    if (refused case final problem?) AppSnack.error(context, refusal?.call(problem) ?? l10n.whatsappGroupNotForYou);
    unawaited(savedTo(ref, const [whatsappGroupsTable]));
    return ran && refused == null;
  }

  /// Opens the invitation the group has at this moment; nothing is copied.
  Future<void> join(String groupId) async {
    Uri? link;
    if (!await run('WhatsApp group not opened', () async => link = await _commands.invitation(workspaceId, groupId))) return;
    if (link case final uri? when context.mounted) await openOutside(context, ref, uri, domain: 'members');
  }

  /// Says or takes back that the person is in the group.
  /// Before it is said, the person reads who is reminded when the group is no longer for them.
  Future<void> sayJoined(String groupId, {required bool joined}) async {
    if (joined && !await askWhatsappGroupJoined(context)) return;
    if (!context.mounted) return;
    await run('WhatsApp group not marked', () => _commands.sayJoined(workspaceId, groupId, joined: joined));
  }

  /// Says or takes back that the link [linkVersion] does not work.
  Future<void> sayBroken(String groupId, {required bool broken, required int linkVersion}) async {
    var counted = false;
    final said = await run('WhatsApp link not reported', () async {
      counted = await _commands.sayBroken(workspaceId, groupId, broken: broken, linkVersion: linkVersion);
    });
    if (!said || !broken || !context.mounted) return;
    AppSnack.success(context, counted ? context.l10n.whatsappGroupBrokenThanks : context.l10n.whatsappGroupBrokenReplaced);
  }
}
