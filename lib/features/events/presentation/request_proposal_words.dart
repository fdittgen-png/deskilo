// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a waiting request would change, as one sentence: the new figure, the one it replaces, and the first day.
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/request_proposal_from_json.dart';
import '../domain/workspace_event.dart';

/// "€180.00 instead of €220.00 a month, from 1 Jan 2027"; null for a kind of request whose own line says all of it.
String? requestProposalText(AppLocalizations l10n, WorkspaceEvent event, MoneyFormat currency, AppFormat format) {
  final proposal = RequestProposal.of(event);
  if (proposal == null) return null;
  final figures = [for (final f in proposal.figures) _figure(l10n, f, currency, format)].join(' · ');
  final from = proposal.from;
  return from == null ? figures : l10n.requestFiguresFrom(figures, format.dates(DateShape.date).format(from));
}

/// One figure with the one it replaces, in the words of its unit.
String _figure(AppLocalizations l10n, ProposalFigure f, MoneyFormat currency, AppFormat format) {
  String said(num v) => switch (f.unit) {
    ProposalUnit.discount || ProposalUnit.share => format.ratePercent(v),
    _ => currency.formatMinor(v.round()),
  };
  final figure = f.before == null ? said(f.after) : l10n.requestFigureInstead(said(f.after), said(f.before!));
  return switch (f.unit) {
    ProposalUnit.month => l10n.requestFigureMonth(figure),
    ProposalUnit.halfDay => l10n.requestFigureHalfDay(figure),
    ProposalUnit.amount => figure,
    ProposalUnit.discount => l10n.requestFigureDiscount(figure),
    ProposalUnit.share => l10n.requestFigureShare(figure),
  };
}
