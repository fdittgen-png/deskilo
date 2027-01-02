// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — what the workspace feature caches, by table. Account-scoped
// entries span workspaces (the person's list, memberships, default
// workspace, the messenger); a workspace target never applies them.
// Composed in lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_map.dart' show kResyncSignal;
import '../../../core/realtime/invalidation_registry.dart';
import 'attention_changes.dart';
import 'attention_providers.dart';
import 'conversation_providers.dart';
import 'local_setup_providers.dart';
import 'member_term_providers.dart';
import 'overview_kpi_providers.dart';
import 'site_figures_providers.dart';
import 'workspace_clock_providers.dart';
import 'workspace_providers.dart';

final workspaceInvalidations = [
  InvalidationContribution(
    const ['members'],
    [workspaceMembersProvider, memberEmailsProvider, myMemberProvider],
  ),
  InvalidationContribution(
    const ['members'],
    [myMembershipsProvider],
    scope: InvalidationScope.account,
  ),
  // A planned change of a membership reports itself by its entry alone: made, decided, applied or called off.
  InvalidationContribution(const ['events'], [memberTermChangesProvider]),
  // The names every feature prints (#2495: moved from reservations).
  InvalidationContribution(
    const ['members', 'profiles'],
    [memberNamesProvider],
  ),
  // #2495: moved from members. #3123 — presence no longer arrives here:
  // the heartbeat writes the unpublished presence table, and the profiles
  // refresh themselves once per heartbeat interval (memberProfiles).
  InvalidationContribution(
    const ['profiles'],
    [memberProfilesProvider],
  ),
  // Flags, granularity, rules and the availability config all derive from
  // the workspace row. #2561 L4: the open days and the working day are the
  // calendar the context captured, so the context re-captures.
  // the date of a test business, for every device in it
  InvalidationContribution(const ['workspace_clocks'], [workspaceClockProvider]),
  InvalidationContribution(
    const ['workspaces'],
    [
      workspaceContextProvider,
      bookingGranularityProvider,
      // #1277 — a renamed word is a workspaces-row change like any other.
      lexiconProvider,
    ],
  ),
  InvalidationContribution(
    const ['workspaces'],
    [myWorkspacesProvider],
    scope: InvalidationScope.account,
  ),
  InvalidationContribution(const ['closure_days'], [workspaceContextProvider]),
  // #458: the default-workspace choice rides the profile row.
  InvalidationContribution(
    const ['profiles'],
    [defaultWorkspaceIdProvider],
    scope: InvalidationScope.account,
  ),
  // #4233 — the Overview's own lines and figures (what waits on a decision,
  // what is overdue) follow a decision, a posting and an invoice: the tab shell
  // keeps the screen alive, so without this it kept its first answer.
  InvalidationContribution(
    const ['events', 'ledger_entries', 'invoices'],
    [attentionProvider, overviewFigureProvider],
  ),
  // What needs you also follows a payment the provider reversed, and the
  // setup still owed: the setup status and the readiness sections are read
  // again when the workspace row, its places or its services change, and the
  // list, which watches them, with them.
  InvalidationContribution(const ['payment_intents'], [attentionProvider]),
  // The menu's count is told which table changed: off the pages that keep the
  // list live, these signs are how it learns of new work, and it reads only
  // the sources the table touched. Missed changes may be of any of them.
  for (final table in attentionTables)
    InvalidationContribution(
      {table, kResyncSignal}.toList(),
      [attentionChangeProvider(table)],
    ),
  InvalidationContribution(
    const ['workspaces', 'levels', 'services'],
    [workspaceSetupStatusProvider, workspaceReadinessProvider],
  ),
  // What the other steps of the setup guide write: the guide shows a step's new value and that it is done as soon as it
  // is saved, beside the list and on every other device.
  InvalidationContribution(
    const ['members', 'fee_bands', 'vat_rates', 'number_sequences', 'validation_policies'],
    [workspaceSetupStatusProvider],
  ),
  // The figures of the sites follow a floor that moved, an invoice, a booking, a purchase and goods that moved.
  InvalidationContribution(
    const ['levels', 'invoices', 'reservations', 'purchase_documents', 'stock_movements'],
    [siteFiguresProvider],
  ),
  InvalidationContribution(const ['member_notes'], [myNotesProvider]),
  // #702 — a MESSAGE lands live or not at all. The family, so whichever
  // thread is open repaints too.
  InvalidationContribution(
    const ['member_notes'],
    [conversationsProvider, conversationMessagesProvider],
    scope: InvalidationScope.account,
  ),
  // A conversation you were just added to, and the roster of one you are in.
  InvalidationContribution(
    const ['conversations', 'conversation_participants'],
    [conversationsProvider, conversationParticipantsProvider],
    scope: InvalidationScope.account,
  ),
];
