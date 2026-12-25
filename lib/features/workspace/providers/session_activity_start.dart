// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seam through which the kinds of activity ticked with the kind of business become categories of services. The
// categories are the money feature's; the app hands over what the sheet needs of them (app/session_wiring.dart), so this
// feature imports none of it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';

/// A category that is in use: its name, and the kind of activity it is; null for one that is a name alone.
typedef StartedActivity = ({String name, String? variant});

/// Why a category was not made: what to say, and whether the ones after it are worth a try (a name that is taken stops
/// nothing else, a lost connection stops all).
typedef ActivityStartRefusal = ({String text, bool goOn});

/// What the sheet of the kind of business reads and does of the categories.
class SessionActivityStart {
  const SessionActivityStart({required this.held, required this.readAgain, required this.save});

  /// The categories in use now.
  final AsyncValue<List<StartedActivity>> held;

  /// Reads them anew: after a failed read, and after a save.
  final void Function() readAgain;

  /// Makes the category [name] an activity of the kind [variant], and nothing else of its own; null when it is there. The
  /// same [requestId] makes it once, however often it is sent.
  final Future<ActivityStartRefusal?> Function(
    AppLocalizations l10n, {
    required String variant,
    required String name,
    required String requestId,
  }) save;
}

/// The categories of a business, by its id; null until the app hands them over, and then no kind of activity is asked.
final sessionActivityStartProvider = Provider.autoDispose.family<SessionActivityStart?, String>((ref, workspaceId) => null);
