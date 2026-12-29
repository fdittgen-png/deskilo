// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads when a connection with a business on another server is refused, by this server or by the other one.
import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';

/// The sentence of [error] when it is about a connection with a business on another server or about the list of servers the
/// operator names, else null.
String? otherServerRefusalText(AppLocalizations l10n, Object error) => switch (serverErrorCode(error)) {
      DkCode.dkr06 => l10n.refusalOtherServerNotNamed,
      DkCode.dkr07 => l10n.refusalOtherServerInvitation,
      DkCode.dkr08 => l10n.refusalOtherServerSilent,
      DkCode.dkr09 => l10n.refusalOtherServerLiveWithTest,
      DkCode.dkr10 => l10n.refusalOtherServerOwn,
      DkCode.dkr11 => l10n.refusalOtherServerPartyLinked,
      DkCode.dkr12 => l10n.refusalOtherServerLinkState,
      DkCode.dkr13 => l10n.refusalOtherServerNoAddress,
      DkCode.dkr14 => l10n.refusalOtherServerCardChanged,
      DkCode.dkr15 => l10n.refusalOtherServerOtherBusiness,
      DkCode.dkr16 => l10n.refusalOtherServerDeclined,
      DkCode.dkr17 => l10n.refusalOtherOrderCurrency,
      DkCode.dkr18 => l10n.refusalOtherOrderSize,
      DkCode.dkr19 => l10n.refusalOtherOrderUnderWay,
      DkCode.dkr20 => l10n.refusalOtherOrderLinesOpen,
      DkCode.dkr21 => l10n.refusalOtherOrderTerms,
      DkCode.dkr22 => l10n.refusalOtherOrderState,
      DkCode.dkr23 => l10n.refusalOtherOrderChoice,
      DkCode.dks02 => _linkedServersText(l10n, serverErrorDetails(error) ?? ''),
      _ => null,
    };

/// Why the operator's list of other servers was not stored: the reason in [details]. Null for the other refusals of a setting.
String? _linkedServersText(AppLocalizations l10n, String details) => switch (details) {
      final d when d.contains('"server_address"') => l10n.refusalLinkedServersAddress,
      final d when d.contains('"own_server"') => l10n.refusalLinkedServersOwn,
      final d when d.contains('"too_many"') => l10n.refusalLinkedServersTooMany,
      _ => null,
    };
