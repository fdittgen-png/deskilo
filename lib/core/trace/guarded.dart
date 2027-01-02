// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show CommercialOutputBlocked;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../backend/business_date_gate.dart';
import '../backend/sent_requests.dart';
import '../data/app_failure_from.dart';
import '../failure/action_stopped.dart';
import '../failure/app_failure.dart';
import '../failure/problem_report.dart';
import '../failure/request_unanswered.dart';
import '../l10n/context_l10n.dart';
import '../observe/task_observer.dart';
import '../privacy/recording_providers.dart';
import '../realtime/saved_to.dart';
import '../ui/app_snack.dart';
import '../validation/pending_validation.dart';
import 'referenced_invoice_unknown.dart';
import 'refusal_text.dart';
import 'server_answer_text.dart';
import 'support_number.dart';
import 'trace_logger.dart';
import 'workspace_context_not_ready.dart';

/// Runs a mutating [action] with THE error boilerplate every call site
/// used to open-code: on failure the error is debug-printed, traced to
/// [TraceLogger] under [domain]/[message], and — when [errorText] is
/// given and [context] still mounted — surfaced as an error snackbar.
///
/// Returns whether the action succeeded, so call sites branch with one
/// line instead of a ten-line try/catch:
///
/// ```dart
/// if (!await runGuarded(context,
///     domain: 'money',
///     message: 'fee band save failed',
///     errorText: context.l10n.workspaceGenericError,
///     action: () => repo.replaceFeeBands(id, bands))) return;
/// ```
///
/// An [ActionStopped] is no failure: traced, not shown, and answered as not done.
///
/// [requestId] is the id a repeat of this action is sent under again: after an answer that did not come, a repeat the
/// server stopped does not say that nothing was saved.
Future<bool> runGuarded(
  BuildContext context, {
  required String domain,
  required String message,
  required Future<void> Function() action,
  String? errorText,
  String? requestId,
}) async {
  // #1012 — every guarded action leaves its start and its end in the
  // trace, so a button that "does nothing" shows a start with no end,
  // and a device that pretends shows what it actually did.
  final what = message.replaceFirst(RegExp(r'\s+failed$'), '');
  TraceLogger.instance.log(TraceLevel.info, domain, '$what — started');
  final watched = taskObserver.started(domain, message);
  try {
    await (requestId == null ? action() : sentRequests.send(requestId, action));
    TraceLogger.instance.log(TraceLevel.info, domain, '$what — done');
    watched?.ended();
    return true;
  } on PendingValidationException catch (e, st) {
    watched?.ended(pending: true);
    // #982 — not a failure: the policy holds the act for a decision. One
    // notice, the same everywhere, and the caller treats it as "not
    // done" (the feed shows the pending request).
    TraceLogger.instance.log(TraceLevel.info, domain, '$message: pending validation ${e.eventId}', stackTrace: st);
    if (context.mounted) {
      AppSnack.info(
        context,
        context.l10n.validationSentForApproval,
      );
    }
    return false;
  } on ActionStopped catch (e, st) {
    watched?.ended();
    TraceLogger.instance.log(TraceLevel.info, domain, '$message: $e', stackTrace: st);
    return false;
  } on Object catch (e, st) {
    watched?.ended(error: e);
    _traceCaught(domain, message, e, st, otherwise: TraceLevel.error);
    final unready = _notReadyText(e);
    if (unready != null && context.mounted) {
      // #3403 -- the reference an action needs is not ready: say so, with or
      // without a caller-supplied text; #4558 -- nor the invoice a credit
      // note must cite.
      AppSnack.error(context, unready(context.l10n));
      return false;
    }
    if (errorText != null && context.mounted) {
      // #1241 — "Something went wrong. Please try again." is the wrong
      // sentence for a dropped connection. It reads as a fault in the
      // app, and it does not tell the reader the one thing they can act on:
      // there is no network and nothing was sent, or (#5908) the answer
      // went missing and what they did may stand.
      //
      // This is the single point every guarded action passes through,
      // so one check covers the whole app. There is no write queue yet
      // (#1241 step 3, which needs the idempotency work first) — saying
      // so plainly is step one, and it ships today.
      //
      // #1305 — and a refusal is not a fault either: "you may not", "your
      // session ended", "someone already decided" each say what to do,
      // where the caller's generic text would only say "try again".
      final l10n = context.l10n;
      // a server that stopped names itself: the details of its answer may read like a lost connection
      final known =
          serverAnswerText(l10n, e) ?? connectionLostText(l10n, e) ?? knownRefusalText(l10n, e, filming: _filmed(context));
      final number = known == null ? supportNumberOf(e) : null;
      AppSnack.error(
        context,
        known ?? errorText,
        detail: number == null ? null : l10n.failureSupportNumber(number),
        // a lost connection may read like a refusal: nothing was refused, so there is no way out to offer
        wayOut: isTransientNetworkFailure(e) ? null : refusalLinkOf(l10n, e),
      );
    }
    return false;
  }
}

/// Whether the page of [context] is filmed; a page without a scope, as a test shows one alone, is not.
bool _filmed(BuildContext context) {
  final ProviderContainer scope;
  try {
    scope = ProviderScope.containerOf(context, listen: false);
  } on StateError catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'ui', 'guarded: no scope for the page', error: e, stackTrace: st);
    return false;
  }
  return scope.read(recordingPrivacyProvider);
}

/// #5136 -- the sentence [runGuarded] shows for [error], for a place that says
/// it itself (a form's problem line, a sheet's own result): held for
/// validation, the reference it needs not ready, a server that was too slow or
/// went away, no connection, a refusal the server worded, else [otherwise].
String guardedFailureText(
  AppLocalizations l10n,
  Object error, {
  required String otherwise,
}) {
  if (error is PendingValidationException) return l10n.validationSentForApproval;
  final unready = _notReadyText(error);
  if (unready != null) return unready(l10n);
  final answer = serverAnswerText(l10n, error);
  if (answer != null) return answer;
  return connectionLostText(l10n, error) ?? knownRefusalText(l10n, error) ?? otherwise;
}

/// #5136 -- a form sheet's [submit], which can no longer leave the form
/// waiting: its answer (null when done, else its refusal), or, when it threw
/// instead of refusing, the trace of that and the sentence of the failure
/// ([guardedFailureText], else the kit's "Not saved. Try again."). The form
/// shows it as it shows a refusal, and can be sent again.
Future<String?> guardSubmit(
  BuildContext context,
  Future<String?> Function() submit, {
  required String form,
}) async {
  final l10n = context.l10n;
  try {
    return await submit();
  } on Object catch (e, st) {
    _traceCaught('ui', 'the save of the form "$form" threw instead of refusing', e, st, otherwise: TraceLevel.error);
    return sayingOf(e, () => guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.kitCommitFailed)));
  }
}

/// #4402 -- a form's save on the same guarded path as [runGuarded]: its start
/// and end in the trace, the observer told, and what it threw traced under
/// [domain]/[message]. It answers instead of showing a snackbar: null when
/// [action] succeeded, else [problem]'s sentence for what it threw, which a
/// sheet says under its fields (or the caller shows). The one place a save
/// catches, so a screen never writes its own try/catch. [requestId] as in
/// [runGuarded].
///
/// [saves] are the tables the form writes. After a success their reads are
/// repeated, and the answer comes when the ones on the screen are there, at
/// the latest after [savedReadsWait]: the form closes over a page that shows
/// what was saved, or that shows it is still reading. A form that names no
/// tables refreshes its page itself.
Future<String?> guardSave({
  required String domain,
  required String message,
  required Future<void> Function() action,
  required String Function(Object error) problem,
  String? requestId,
  SavedTables? saves,
}) async {
  final what = message.replaceFirst(RegExp(r'\s+failed$'), '');
  TraceLogger.instance.log(TraceLevel.info, domain, '$what — started');
  final watched = taskObserver.started(domain, message);
  try {
    await (requestId == null ? action() : sentRequests.send(requestId, action));
    TraceLogger.instance.log(TraceLevel.info, domain, '$what — done');
    watched?.ended();
  } on Object catch (e, st) {
    watched?.ended(error: e);
    _traceCaught(domain, message, e, st, otherwise: TraceLevel.warn);
    return sayingOf(e, () => problem(e));
  }
  // It is saved, whatever becomes of the reads: outside of what turns an error into "not saved".
  await saves?.readAgain();
  return null;
}

/// #4402 -- a read a screen needs before it can go on (the item behind an
/// editor, the variants of a sheet): [read]'s value, or, when it threw, the
/// trace of it under [domain]/[message] and [fallback]'s answer for the error
/// (which may say so on the screen). The one place such a read catches.
Future<T> guardRead<T>({
  required String domain,
  required String message,
  required Future<T> Function() read,
  required T Function(Object error) fallback,
}) async {
  try {
    return await read();
  } on Object catch (e, st) {
    _traceCaught(domain, message, e, st, otherwise: TraceLevel.warn);
    return sayingOf(e, () => fallback(e));
  }
}

/// The server's own refusal codes (`DKL04`, `DK409`): a sentence for the
/// person, never a fault of the app.
final _ownRefusalCode = RegExp(r'^DK[A-Z0-9]{3}$');

/// The trace of what a guarded action caught, at the level its kind deserves:
/// an answer that could not be read or a defect of the app is an error, which
/// the reporter may send; a refusal the server worded itself is an answer, a
/// warning that stays on the device. Anything else (a lost connection, a
/// database error, a local [StateError]) keeps the level the guard always gave
/// it, [otherwise]: nothing proves it is one or the other.
void _traceCaught(
  String domain,
  String message,
  Object error,
  StackTrace stack, {
  required TraceLevel otherwise,
}) {
  final failure = appFailureFrom(error);
  final level = switch (failure) {
    _ when isReportableFailure(failure) => TraceLevel.error,
    Refusal(:final code?) when _ownRefusalCode.hasMatch(code) =>
      TraceLevel.warn,
    _ => otherwise,
  };
  if (level == TraceLevel.error) {
    // Through `error`, which holds a single dropped connection down to a
    // warning and raises a run of them.
    TraceLogger.instance.error(domain, message, error: error, stackTrace: stack);
  } else {
    TraceLogger.instance.warn(domain, message, error: error, stackTrace: stack);
  }
}

/// What an action that could not start because something it reads was not
/// there says, or one whose answer did not come; null for any other failure.
String Function(AppLocalizations l10n)? _notReadyText(Object error) =>
    switch (error) {
      BusinessDateUnknown() => (l10n) => l10n.systemDateUnread,
      WorkspaceContextNotReady() => (l10n) => l10n.workspaceTaxContextNotReady,
      ReferencedInvoiceUnknown() => (l10n) => l10n.invoiceCreditNoteCitedUnknown,
      // #4162 -- a line an e-invoice format cannot state yet: said, never generic
      CommercialOutputBlocked() => (l10n) => l10n.einvoiceCommercialLinesNotYet,
      // it may be recorded, and is sent again under its own id
      RequestUnanswered() => (l10n) => l10n.requestUnanswered,
      _ => null,
    };
