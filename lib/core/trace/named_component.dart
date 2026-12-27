// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale of an item made of others is refused for one of its components: the code and the detail are those of any
// shortage, and the hint holds the component's name. Read here for every way of selling, and nowhere else.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'trace_logger.dart';

/// The refusals of a sale whose hint is the name of a component.
const _componentCodes = {DkCode.dkg02, DkCode.dkg03, DkCode.dkg15, DkCode.dkg25, DkCode.dkj11, DkCode.dki01};

/// The name of the component [error] was refused for; null when the refusal names none.
String? namedComponentOf(Object error) {
  if (!_componentCodes.contains(serverErrorCode(error))) return null;
  final name = serverErrorHint(error)?.trim() ?? '';
  return name.isEmpty ? null : name;
}

/// The sentence of a sale refused for a component, with the component's name; null for every other refusal. An invoice
/// that could not be issued says the name beside the line instead.
String? componentRefusalText(AppLocalizations l10n, Object error) {
  final name = namedComponentOf(error);
  if (name == null) return null;
  final short = _shortOf(error);
  return switch (serverErrorCode(error)) {
    DkCode.dkg02 => l10n.refusalComponentUnit(name),
    DkCode.dkg15 => l10n.refusalComponentExpired(name),
    // the till and a charge refuse with the first code, a delivery with the second
    DkCode.dkg25 || DkCode.dkj11 => l10n.refusalComponentPieces(name),
    DkCode.dkg03 when short.expired => l10n.refusalComponentExpired(name),
    DkCode.dkg03 => switch (short) {
      (:final held?, :final asked?, expired: _) => l10n.refusalComponentShortBy(name, held, asked),
      _ => l10n.refusalComponentShort(name),
    },
    _ => null,
  };
}

/// What there is of the component and what the sale needs, where the detail of [error] tells it, and whether goods past
/// their date are what is missing.
({String? held, String? asked, bool expired}) _shortOf(Object error) {
  const unsaid = (held: null, asked: null, expired: false);
  final details = serverErrorDetails(error);
  if (details == null || details.isEmpty) return unsaid;
  try {
    final r = JsonReader.of(jsonDecode(details), context: DkCode.dkg03);
    return (
      held: r.stringOrNull('held') ?? r.stringOrNull('have'),
      asked: r.stringOrNull('asked'),
      expired: r.stringOrNull('reason') == 'expired',
    );
  } on Object catch (e, st) {
    // a detail that is not JSON costs the quantities, never the name
    TraceLogger.instance.log(TraceLevel.debug, 'stock', 'the detail of a short component was not read', error: e, stackTrace: st);
    return unsaid;
  }
}
