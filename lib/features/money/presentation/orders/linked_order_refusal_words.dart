// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../core/codes/dk_code.dart';
import '../../../../core/trace/feature_refusals.dart';
import '../../../../l10n/app_localizations.dart';

/// Registers the words for a proposal to a linked business that the server refuses.
void registerLinkedOrderRefusals() => FeatureRefusals.register(_linkedOrderRefusalWords);

/// Why a proposal, or the answer to one, was refused, as the server names it beside the code.
enum _Reason {
  noLink('no_link'),
  copy('copy'),
  feature('feature'),
  currency('currency'),
  document('document'),
  stale('stale'),
  answered('answered'),
  notOpen('not_open'),
  draftOpen('draft_open'),
  noOrder('no_order'),
  unknown('');

  const _Reason(this.wire);

  /// The reason in the server's word.
  final String wire;

  /// The reason a detail names, or [unknown].
  static _Reason of(String? detail) => values.firstWhere((r) => r.wire == detail, orElse: () => unknown);
}

/// What stands against a line, as the detail that names the line ends.
enum _LineReason {
  received('received'),
  billed('billed'),
  price('price');

  const _LineReason(this.wire);

  /// The reason in the server's word.
  final String wire;

  /// The reason a detail ends with, or [price].
  static _LineReason of(String? word) => values.firstWhere((r) => r.wire == word, orElse: () => price);
}

/// The line named by the details `line_3_price`, `line_3_received` and `line_3_billed:F-77`, with the bill of the last.
final _line = RegExp(r'^line_(\d+)_(price|received|billed)(?::(.*))?$', dotAll: true);

/// Why a line cannot be handed over or changed, by the detail that names it; null for a detail that names no line.
String? _lineWords(AppLocalizations l10n, String? details) {
  final match = _line.firstMatch(details ?? '');
  final line = match?.group(1);
  if (match == null || line == null) return null;
  return switch (_LineReason.of(match.group(2))) {
    _LineReason.received => l10n.linkedOrderRefusedLineReceived(line),
    _LineReason.billed => l10n.linkedOrderRefusedLineBilled(line, match.group(3) ?? ''),
    _LineReason.price => l10n.linkedOrderRefusedLinePrice(line),
  };
}

/// What to tell a person whose proposal to a linked business, or whose answer to one, was refused; null for a code of
/// another subject.
String? _linkedOrderRefusalWords(AppLocalizations l10n, String code, String? details) {
  final reason = _Reason.of(details);
  return switch (code) {
    DkCode.dkq22 => switch (reason) {
      _Reason.feature => l10n.linkedOrderRefusedFeature,
      _Reason.copy => l10n.linkedOrderRefusedCopy,
      _ => l10n.linkedOrderRefusedNoLink,
    },
    DkCode.dkq19 =>
      _lineWords(l10n, details) ??
          (reason == _Reason.currency ? l10n.linkedOrderRefusedCurrency : l10n.linkedOrderRefusedDocument),
    DkCode.dkq20 => switch (reason) {
      _Reason.answered => l10n.linkedOrderRefusedAnswered,
      _Reason.notOpen => l10n.linkedOrderRefusedNotOpen,
      _Reason.draftOpen => l10n.linkedOrderRefusedDraftOpen,
      _Reason.noOrder => l10n.linkedOrderRefusedNoOrder,
      _ => l10n.linkedOrderRefusedStale,
    },
    DkCode.dkq21 => l10n.linkedOrderRefusedService,
    _ => null,
  };
}
