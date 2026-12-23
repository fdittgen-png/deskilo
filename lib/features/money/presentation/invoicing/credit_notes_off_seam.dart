// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seam an invoice's page asks when credit notes are switched off: features
// are switched in the workspace module, and the composition root
// (lib/app/feature_sheets_wiring.dart) hands its question over.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Offers to switch credit notes on; true once they are on.
typedef CreditNotesSwitchOn = Future<bool> Function(BuildContext context, WidgetRef ref);

/// The question in use, or null where none is wired in: credit notes stay off.
final creditNotesSwitchOnProvider = Provider<CreditNotesSwitchOn?>((_) => null);
