// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Sophie Martin is here already": what a form that makes a person or a company says under its fields when one of them is
// left and the record exists. It stops nothing: a question that fails says nothing, and saving goes on beside it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../help/help_anchors.dart';
import '../help/help_dot.dart';
import '../i18n/app_format.dart';
import '../i18n/format_controller.dart';
import '../ids/request_id.dart';
import '../l10n/context_l10n.dart';
import '../privacy/recording_providers.dart';
import '../theme/app_spacing.dart';
import '../trace/trace_logger.dart';
import '../ui/adaptive/task_surface.dart';
import '../ui/form_kit.dart';
import 'same_person.dart';
import 'same_person_port_provider.dart';

/// The question of one open form: what it holds is compared each time a field is left, and what the person answered is
/// kept until the form saved its record.
class AlreadyHere extends ChangeNotifier {
  AlreadyHere({required this.port, required this.workspaceId, required this.facts, required this.take, ({String? about, bool leaves}) form = (about: null, leaves: false), this.filmed})
    : about = form.about,
      leaves = form.leaves {
    // what the form opened with was not typed here: it is no reason to ask
    _asked = facts().key;
    FocusManager.instance.addListener(_left);
  }

  /// The question of a form of [workspaceId], through the providers of [scope], which outlives the form.
  AlreadyHere.within(
    ProviderContainer scope, {
    required String workspaceId,
    required PersonFacts Function() facts,
    required VoidCallback? Function(PersonHit hit) take,
    String? about,
    bool leaves = false,
  }) : this(
         port: () => scope.read(samePersonPortProvider),
         workspaceId: workspaceId,
         facts: facts,
         take: take,
         form: (about: about, leaves: leaves),
         filmed: () => scope.read(recordingPrivacyProvider),
       );

  /// The way to the server, looked up when it is needed: a form without one works as before.
  final SamePersonPort? Function() port;
  final String workspaceId;

  /// Whether the app is being filmed: a hit would show a true name, so nothing is asked.
  final bool Function()? filmed;

  /// What the form holds now.
  final PersonFacts Function() facts;

  /// The way to go on with a record that is here, or null when the reader has none: the button is then not there.
  final VoidCallback? Function(PersonHit hit) take;

  /// The id of the person the form was opened for, when there is one: that they are here is known and not said.
  final String? about;

  /// Whether taking one closes the form around the lines; a form that closes itself says no.
  final bool leaves;

  /// The facts last asked about, by their key; null when the question about them failed.
  String? _asked;

  /// Counts the questions, so that the answer to an older one is dropped.
  int _question = 0;
  bool _closed = false;
  SamePersonAnswer _answer = (hits: const [], more: false);
  final _others = <String, PersonHit>{};

  /// The hits still open: those answered with "It is somebody else" are gone.
  List<PersonHit> get hits =>
      [for (final hit in _answer.hits) if (hit.id != about && !_others.containsKey(hit.id)) hit];

  /// Whether there are more records like these.
  bool get more => _answer.more;

  /// The focus moved, so a field was left: asks when what counts has changed.
  void _left() {
    final now = facts();
    if (_closed || now.key == _asked) return;
    unawaited(_ask(now));
  }

  /// Asks about [now]; a failure is not said, and the next field that is left asks again.
  Future<void> _ask(PersonFacts now) async {
    final question = ++_question;
    _asked = now.key;
    SamePersonAnswer? answer = (hits: const [], more: false);
    final port = this.port();
    if (port != null && now.countsForSomething && !(filmed?.call() ?? false)) {
      try {
        answer = await port.ask(workspaceId, now);
      } on Object catch (e, st) {
        // the form goes on without the answer: it was an offer, nothing depends on it. Only the kind of the failure is
        // kept, for what was typed stands in no log.
        TraceLogger.instance.warn('people', 'who is here already was not answered', error: e.runtimeType, stackTrace: st);
        answer = null;
      }
    }
    if (_closed || question != _question) return;
    if (answer == null) {
      _asked = null;
      return;
    }
    _answer = answer;
    notifyListeners();
  }

  /// "It is somebody else": [hit] leaves this form and is remembered for when the record is saved.
  void isSomebodyElse(PersonHit hit) {
    _others[hit.id] = hit;
    notifyListeners();
  }

  /// Remembers for the record [id] of [kind], now saved, whom it is not. The caller does not wait for it: a pair that
  /// could not be written is only asked about once more.
  Future<void> saved(PersonHitKind kind, String id) async {
    // a record that turned out to be one of them is not told apart from itself
    final others = [for (final hit in _others.values) if (hit.id != id) hit];
    if (others.isEmpty) return;
    _others.clear();
    final port = this.port();
    if (port == null) return;
    final requestId = newRequestId();
    for (var sent = 0; sent < _sendsAtMost; sent++) {
      try {
        await port.tellApart(workspaceId, kind: kind, id: id, others: others, requestId: requestId);
        return;
      } on Object catch (e, st) {
        // sent again under the same id, so an answer that was lost is not a second pair
        TraceLogger.instance.warn('people', 'a pair told apart was not written', error: e.runtimeType, stackTrace: st);
        continue;
      }
    }
  }

  /// How often a pair is sent before it is left to the next question.
  static const _sendsAtMost = 3;

  @override
  void dispose() {
    _closed = true;
    FocusManager.instance.removeListener(_left);
    super.dispose();
  }
}

/// Closes the form of [context] for somebody who is here: the person chose this way out, so what was typed is not asked
/// about.
void _leaveForm(BuildContext context) {
  TaskSession.maybeOf(context)?.completed();
  Navigator.of(context).pop();
}

/// The hits of [here] whose reason is one of [reasons], each under the field it was found by; all of them without.
class AlreadyHereLines extends StatelessWidget {
  const AlreadyHereLines(this.here, {this.reasons, super.key});

  final AlreadyHere here;
  final Set<String>? reasons;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: here,
    builder: (context, _) {
      final hits = [for (final hit in here.hits) if (reasons?.contains(hit.reason) ?? true) hit];
      if (hits.isEmpty) return const SizedBox.shrink();
      return Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // one symbol for the whole form: two fields can each have found somebody
            for (final hit in hits) _HitLine(here: here, hit: hit, help: hit == here.hits.first),
            if (here.more && hits.last == here.hits.last)
              Text(context.l10n.alreadyHereMore, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
    },
  );
}

/// One hit: how sure it is, who it is, the two answers, and beside the first the way to the guide. A name alone is a quiet line that asks nothing and can only be
/// taken; a person beside a company is only said.
class _HitLine extends StatelessWidget {
  const _HitLine({required this.here, required this.hit, required this.help});

  final AlreadyHere here;
  final PersonHit hit;

  /// Whether the help symbol stands beside it.
  final bool help;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final same = hit.relation == PersonHitRelation.same;
    final taken = same ? here.take(hit) : null;
    final take = taken == null
        ? null
        : () {
            taken();
            if (here.leaves) _leaveForm(context);
          };
    final quiet = hit.strength == PersonHitStrength.nameOnly;
    return Padding(
      key: ValueKey('already-here-${hit.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (same && !quiet)
                      Text(
                        hit.strength == PersonHitStrength.probably ? l10n.alreadyHereProbably : l10n.alreadyHereCouldBe,
                        style: theme.textTheme.titleSmall,
                      ),
                    Text(
                      _text(l10n, appFormatOf(context), hit),
                      style: quiet ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              if (help) HelpDot(l10n.helpTopicAlreadyHere, anchor: HelpAnchor.membersAlreadyHere),
            ],
          ),
          // the name alone is no question: many people share one, so nothing is there to be answered with no
          if (take != null || (same && !quiet)) ...[
            const FormGap.small(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (take != null && quiet)
                  TextButton(key: ValueKey('already-here-take-${hit.id}'), onPressed: take, child: Text(l10n.alreadyHereTake)),
                if (take != null && !quiet)
                  OutlinedButton(key: ValueKey('already-here-take-${hit.id}'), onPressed: take, child: Text(l10n.alreadyHereTake)),
                if (!quiet)
                  TextButton(
                    key: ValueKey('already-here-other-${hit.id}'),
                    onPressed: () => here.isSomebodyElse(hit),
                    child: Text(l10n.alreadyHereOther),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Who [hit] is, in one sentence: "Sophie Martin is here already: customer since March 2026, 3 invoices".
String _text(AppLocalizations l10n, AppFormat format, PersonHit hit) {
  String month(DateTime day) => format.dates(DateShape.monthYear).format(day);
  final since = hit.since;
  final what = [
    switch (hit.kind) {
      PersonHitKind.customer => since == null ? l10n.alreadyHereCustomer : l10n.alreadyHereCustomerSince(month(since)),
      PersonHitKind.member => since == null ? l10n.organisationRoleMember : l10n.alreadyHereMemberSince(month(since)),
      PersonHitKind.client => l10n.alreadyHereClient,
      PersonHitKind.formerMember => switch (hit.until) {
        final until? => l10n.alreadyHereWasMemberUntil(month(until)),
        null => l10n.alreadyHereWasMember,
      },
      PersonHitKind.teacher => l10n.alreadyHereTeaches,
      PersonHitKind.supplier => l10n.alreadyHereSupplier,
      PersonHitKind.customerContact || PersonHitKind.supplierContact => l10n.alreadyHereContactAt(hit.of ?? ''),
    },
    if (hit.roles.contains('customer')) l10n.alreadyHereCustomer,
    if (hit.roles.contains('teacher')) l10n.alreadyHereTeaches,
    if (hit.roles.contains('supplier')) l10n.alreadyHereSupplier,
    if (hit.invoices case final count? when count > 0) l10n.invoiceCountShown(count),
    if (hit.archived) l10n.suppliersArchivedTag,
  ].join(', ');
  return switch (hit.relation) {
    PersonHitRelation.same => l10n.alreadyHereIs(hit.name, what),
    PersonHitRelation.worksFor => l10n.alreadyHereWorksFor(hit.name, what),
    PersonHitRelation.contactOf => l10n.alreadyHereContactOf(hit.name, what),
  };
}
