// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seam of a button whose work needs a second function: the page belongs to one function, and this one press asks for
// another that the business may have switched off. Functions are named and switched in the workspace feature; the app hands
// them over (lib/app/needed_functions.dart), so that no page imports it for this.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../failure/action_stopped.dart';

/// A function that a button needs besides the one its page belongs to.
enum NeededFunction {
  /// Invoices to customers.
  customerInvoices,

  /// The expenses, which the suppliers belong to.
  expenses,

  /// The booking of places.
  placeBooking,
}

/// Builds the button; [ready] says whether its function is on, and the button is inactive while it is not.
typedef NeededFunctionButton = Widget Function(BuildContext context, {required bool ready});

/// What the app knows of the functions a button may need.
abstract interface class NeededFunctions {
  /// The [button] and, while [function] is switched off, the sentence that says so under it, both as [align] says.
  Widget around(NeededFunction function, {required NeededFunctionButton button, required CrossAxisAlignment align});

  /// Whether [function] is off in the business as it is stored now, read again from the server.
  Future<bool> isOffNow(WidgetRef ref, NeededFunction function);
}

/// The functions of the running app, or null where none are handed over: every button is then ready, and the server alone
/// refuses.
final neededFunctionsProvider = Provider<NeededFunctions?>((_) => null);

/// A button that needs [function]: it stays where it is while that is switched off, inactive, and says what it needs.
class NeedsFunction extends ConsumerWidget {
  const NeedsFunction({super.key, required this.function, required this.button, this.align = CrossAxisAlignment.start});

  final NeededFunction function;
  final NeededFunctionButton button;

  /// Where the button and the words stand: at the start, at the end as in a form, or over the whole width.
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(neededFunctionsProvider)?.around(function, button: button, align: align) ?? button(context, ready: true);
}

/// Whether [function] was switched off since the page read it, asked after the server refused. False where nobody can say.
Future<bool> neededFunctionWentOff(WidgetRef ref, NeededFunction function) async {
  if (!ref.context.mounted) return false;
  return await ref.read(neededFunctionsProvider)?.isOffNow(ref, function) ?? false;
}

/// Runs [write], which needs [function]. When it fails because that was switched off meanwhile, it only stops
/// ([ActionStopped]): the page has read the switch again and says what it needs, so no error is shown beside it.
Future<void> writeNeeding(WidgetRef ref, NeededFunction function, Future<void> Function() write) async {
  try {
    await write();
  } on Object {
    if (await neededFunctionWentOff(ref, function)) throw ActionStopped('${function.name} was switched off meanwhile');
    rethrow;
  }
}
