// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 3) -- recording the customer's answer to a sent quote: accepted or
// declined, the date of the answer, how it reached the issuer and a reference.
// It is the ISSUER'S record of an answer received outside the app, said as such;
// never the customer's signature, and it invoices nothing. The server decides
// (an offer past its validity cannot be accepted, whatever date is typed).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_quote.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_quote_providers.dart';
import 'quote_text.dart';

/// The sources the issuer can name, by the server's own words.
enum _QuoteSource {
  receivedOutsideApp('received_outside_app'),
  verbal('verbal'),
  email('email'),

  /// Also any source this app has no word for.
  other('other');

  const _QuoteSource(this.wire);

  final String wire;

  static _QuoteSource fromWire(String raw) {
    for (final s in values) {
      if (s.wire == raw) return s;
    }
    return other;
  }
}

/// The sources as the server stores them, in the order offered.
final List<String> _decisionSources = [for (final s in _QuoteSource.values) s.wire];

/// What a source is called on screen.
String quoteSourceLabel(AppLocalizations l10n, String source) => switch (_QuoteSource.fromWire(source)) {
  _QuoteSource.receivedOutsideApp => l10n.quoteSourceReceived,
  _QuoteSource.verbal => l10n.quoteSourceVerbal,
  _QuoteSource.email => l10n.quoteSourceEmail,
  _QuoteSource.other => l10n.quoteSourceOther,
};

/// The sheet that records the customer's answer to a sent quote.
abstract final class QuoteDecisionSheet {
  /// Opens the sheet over [quote]'s current sent revision; true when the
  /// answer was recorded.
  static Future<bool> show(
    BuildContext context, {
    required String workspaceId,
    required CustomerQuote quote,
  }) => _open(context, workspaceId, quote);

  static Future<bool> _open(
    BuildContext context,
    String workspaceId,
    CustomerQuote quote,
  ) {
    final revision = quote.current;
    if (revision == null) return Future.value(false);
    final l10n = context.l10n;
    final state = _Answer();
    // #4853 -- the sheet reads and saves through the app's providers, never through the page that opened it: the
    // page under the panel may be built again while it is open (a window that changes size), and a reference to the
    // page that went would fail the sheet's build and the save -- the answer lost, the panel a broken part.
    final ref = ProviderScope.containerOf(context, listen: false);
    return showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.quoteRecordAnswer,
        submitLabel: l10n.quoteRecordAnswer,
        submitKey: const ValueKey('quote-decision-submit'),
        onDispose: state.evidence.dispose,
        onSubmit: () async {
          final outcome = await ref.read(customerQuoteCommandProvider).recordDecision(
            workspaceId,
            quote.id,
            QuoteDecisionInput(
              accepted: state.accepted,
              revision: revision.revision,
              decidedOn: state.decidedOn ?? ref.read(businessDayProvider),
              source: state.source,
              evidence: state.evidence.text.trim(),
            ),
          );
          if (outcome is CommandDone) {
            // the server kept the answer: the quote and the list are read again now
            ref
              ..invalidate(customerQuotesProvider(workspaceId))
              ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: quote.id)));
          }
          return switch (outcome) {
            CommandDone() => null,
            CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)) => quoteRefusalText(l10n, refusal),
            _ => l10n.quoteUnreached,
          };
        },
        builder: (context, refresh) => _fields(context, state, refresh, revision, ref.read(businessDayProvider)),
      ),
    );
  }
}

/// What the issuer has entered so far.
class _Answer {
  bool accepted = true;

  /// The day the person chose; null until they do, and then the business's day is read when it is used.
  DateTime? decidedOn;
  String source = 'received_outside_app';
  final evidence = TextEditingController();
}

List<Widget> _fields(
  BuildContext context,
  _Answer state,
  VoidCallback refresh,
  QuoteRevision revision,
  DateTime today,
) {
  final l10n = context.l10n;
  return [
    Text(l10n.quoteIssuerRecordsNote, key: const ValueKey('quote-decision-note')),
    const FormGap(),
    Wrap(
      key: const ValueKey('quote-decision-choice'),
      spacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('quote-decision-accepted'),
          label: Text(l10n.quoteAnswerAccepted),
          selected: state.accepted,
          onSelected: (_) {
            state.accepted = true;
            refresh();
          },
        ),
        ChoiceChip(
          key: const ValueKey('quote-decision-declined'),
          label: Text(l10n.quoteAnswerDeclined),
          selected: !state.accepted,
          onSelected: (_) {
            state.accepted = false;
            refresh();
          },
        ),
      ],
    ),
    const FormGap(),
    AppDateField(
      key: const ValueKey('quote-decided-on'),
      label: l10n.quoteFieldDecidedOn,
      value: state.decidedOn ?? today,
      first: revision.issuedOn,
      onChanged: (d) {
        state.decidedOn = d.date ?? state.decidedOn;
        refresh();
      },
    ),
    const FormGap(),
    DropdownButtonFormField<String>(
      key: const ValueKey('quote-decision-source'),
      isExpanded: true,
      initialValue: state.source,
      decoration: InputDecoration(labelText: l10n.quoteFieldSource),
      items: [
        for (final s in _decisionSources)
          DropdownMenuItem(
            value: s,
            child: Text(quoteSourceLabel(l10n, s), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        state.source = v ?? state.source;
        refresh();
      },
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('quote-decision-evidence'),
      controller: state.evidence,
      label: l10n.quoteFieldEvidence,
    ),
  ];
}
