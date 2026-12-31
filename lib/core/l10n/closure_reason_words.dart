// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page says as the reason of a closure day. A public holiday is stored under the key the server gave it, so that
// everybody reads it in their own language; a reason somebody typed is stored and shown as it was typed.
import '../../l10n/app_localizations.dart';

/// The words for [reason]: the name of the public holiday whose key it is, else [reason] itself. Only the exact key is
/// a key, and one this version does not know is shown as it is: a newer server may name a day this app has no word for.
String closureReasonText(AppLocalizations l10n, String reason) =>
    switch (_Holiday.values.asNameMap()[reason]) {
      _Holiday.newYear => l10n.holidayNewYear,
      _Holiday.easterMonday => l10n.holidayEasterMonday,
      _Holiday.labourDay => l10n.holidayLabourDay,
      _Holiday.victory1945 => l10n.holidayVictory1945,
      _Holiday.ascension => l10n.holidayAscension,
      _Holiday.whitMonday => l10n.holidayWhitMonday,
      _Holiday.nationalDay => l10n.holidayNationalDay,
      _Holiday.assumption => l10n.holidayAssumption,
      _Holiday.allSaints => l10n.holidayAllSaints,
      _Holiday.armistice => l10n.holidayArmistice,
      _Holiday.christmas => l10n.holidayChristmas,
      _Holiday.goodFriday => l10n.holidayGoodFriday,
      _Holiday.germanUnity => l10n.holidayGermanUnity,
      _Holiday.boxingDay => l10n.holidayBoxingDay,
      null => reason,
    };

/// The public holidays the server names by key; the key is the name.
enum _Holiday {
  newYear,
  easterMonday,
  labourDay,
  victory1945,
  ascension,
  whitMonday,
  nationalDay,
  assumption,
  allSaints,
  armistice,
  christmas,
  goodFriday,
  germanUnity,
  boxingDay,
}
