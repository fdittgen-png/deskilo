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
  unknown('');

  const _Reason(this.wire);

  /// The reason in the server's word.
  final String wire;

  /// The reason a detail names, or [unknown].
  static _Reason of(String? detail) => values.firstWhere((r) => r.wire == detail, orElse: () => unknown);
}

/// The line named by the detail `line_3_price`.
final _linePrice = RegExp(r'^line_(\d+)_price$');

/// What to tell a person whose proposal to a linked business, or whose answer to one, was refused; null for a code of
/// another subject.
String? _linkedOrderRefusalWords(AppLocalizations l10n, String code, String? details) {
  final reason = _Reason.of(details);
  return switch (code) {
    DkCode.dkq18 => switch (reason) {
      _Reason.feature => l10n.linkedOrderRefusedFeature,
      _Reason.copy => l10n.linkedOrderRefusedCopy,
      _ => l10n.linkedOrderRefusedNoLink,
    },
    DkCode.dkq19 => switch (_linePrice.firstMatch(details ?? '')?.group(1)) {
      final line? => l10n.linkedOrderRefusedLinePrice(line),
      _ => reason == _Reason.currency ? l10n.linkedOrderRefusedCurrency : l10n.linkedOrderRefusedDocument,
    },
    DkCode.dkq20 => reason == _Reason.answered ? l10n.linkedOrderRefusedAnswered : l10n.linkedOrderRefusedStale,
    DkCode.dkq21 => l10n.linkedOrderRefusedService,
    _ => null,
  };
}
