// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../demo/demo_loader.dart' show loadLookLibrary;
import '../l10n/context_l10n.dart';
import '../trace/refusal_text.dart';
import '../trace/trace_logger.dart';
import 'data/look_scenario.dart';
import 'data/look_visit.dart';
import 'look_providers.dart';

// what a page needs to offer a visit
export 'data/look_scenario.dart' show LookBusiness, LookOffer, LookScenario, LookSight;
export 'data/look_visit.dart' show LookFrom;

/// Begins a visit at [business] of [scenario] with [sight], in the app that [ref] belongs to; [from] is where the visitor comes back to.
/// Nothing begins once [still] says no: whoever asked went on to something else. Null when it began, else why it did not, in words.
Future<String?> beginLook(
  WidgetRef ref,
  LookScenario scenario,
  LookBusiness business,
  LookSight sight, {
  LookFrom from = LookFrom.page,
  bool Function()? still,
}) async {
  final context = ref.context;
  final l10n = context.l10n;
  bool wanted() => context.mounted && (still?.call() ?? true);
  try {
    await loadLookLibrary();
    if (!wanted()) return null;
    await ref.read(lookVisitProvider.notifier).enter(scenario, business, sight, from: from, still: wanted);
    return null;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('look', 'a visit did not begin', error: e, stackTrace: st);
    return knownRefusalText(l10n, e) ?? l10n.lookEnterFailed;
  }
}
