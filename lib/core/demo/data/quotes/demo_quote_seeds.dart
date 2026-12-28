// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the quotes a Demo space opens with: a sent one with its later revisions, one accepted, a draft.
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteSeeds {
  DemoQuoteSeeds(this._b);

  final DemoQuoteBook _b;

  void sent(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime issuedOn,
    required DateTime validUntil,
    required ({String notes, List<List<StandaloneLine>> amendments}) extras,
  }) {
    final q = _b.newQuote(subjectId);
    for (final revLines in [lines, ...extras.amendments]) {
      q.revisions.add(
        DemoQuoteRevision(
          q.revisions.length + 1,
          issuedOn,
          validUntil,
          _b.withIds(revLines),
          notes: extras.notes,
        ),
      );
    }
    for (final rev in q.revisions) {
      _b.freeze(workspaceId, q, rev);
      rev.superseded = rev != q.revisions.last;
    }
    q.status = QuoteStatus.sent;
    _b.of(workspaceId).add(q);
  }

  void accepted(
    String workspaceId,
    int index, {
    required DateTime decidedOn,
    required String source,
  }) {
    final q = _b.of(workspaceId)[index];
    q
      ..status = QuoteStatus.accepted
      ..decision = QuoteDecision(
        accepted: true,
        revision: q.revisions.last.revision,
        decidedOn: decidedOn,
        source: source,
        evidence: '',
      );
  }

  void draft(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime issuedOn,
    required DateTime validUntil,
    String? termsProfileId,
    QuoteHeader header = const QuoteHeader(),
  }) {
    final q = _b.newQuote(subjectId);
    q.revisions.add(
      DemoQuoteRevision(1, issuedOn, validUntil, _b.withIds(lines))
        ..termsProfileId = termsProfileId
        ..header = header,
    );
    _b.of(workspaceId).add(q);
  }
}
