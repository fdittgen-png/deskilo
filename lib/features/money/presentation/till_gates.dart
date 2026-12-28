// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366, #4367, #4746 -- what stands before the till sells: the country's operations ready, and where the business runs
// till sessions an open till (the only one, or the cashier's pick; none open offers to open one). What is missing is said
// in words, with what to do.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_metrics.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/counter_till.dart';
import '../domain/till_drawer.dart';
import '../providers/till_drawer_providers.dart';
import '../providers/till_providers.dart';
import 'counter_readiness_panel.dart';
import 'till_commissioning_panel.dart';
import 'till_counter.dart';
import 'till_item_count.dart';
import 'till_text.dart';

/// The till opens only where the country's operations are supported (#4366), then (#4367) on an open till where the
/// business runs till sessions.
class TillReadinessGate extends ConsumerWidget {
  const TillReadinessGate({
    super.key,
    required this.workspaceId,
    required this.keys,
    this.scan,
    required this.currency,
  });

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ref
        .watch(tillReadinessProvider(workspaceId))
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => _Notice(
            text: tillProblemText(l10n, e),
            onRetry: () => ref.invalidate(tillReadinessProvider(workspaceId)),
          ),
          data: (readiness) => readiness.sells
              ? TillUncommissionedNotice(
                  readiness: readiness,
                  child: _SessionGate(
                    workspaceId: workspaceId,
                    keys: keys,
                    scan: scan,
                    currency: currency,
                  ),
                )
              : _Notice(
                  key: const ValueKey('till-not-ready'),
                  text: readiness.unknownCountry
                      ? l10n.tillReadinessUnknownCountry(readiness.country)
                      : readiness.blocking.isEmpty
                      ? l10n.tillNotCommissioned
                      : l10n.tillNotReady(
                          [
                            for (final o in readiness.blocking)
                              tillOperationName(l10n, o),
                          ].join(', '),
                        ),
                  hint: l10n.tillNotReadyHint,
                  detail: readiness.unknownCountry
                      ? null
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CounterReadinessPanel(
                              readiness: readiness,
                              items: tillItemsToSell(ref, workspaceId: workspaceId, keys: keys, window: MediaQuery.sizeOf(context)),
                              workspaceId: workspaceId,
                            ),
                            TillCommissioningPanel(workspaceId: workspaceId, readiness: readiness),
                          ],
                        ),
                ),
        );
  }
}

/// #4367 -- a business that runs till sessions sells only on a till with an open session: the open tills are read, the one
/// that sells is chosen (the only one open, or the cashier's pick), and with none open the till offers to open one. A
/// business that does not run them sells as before, on no till.
class _SessionGate extends ConsumerWidget {
  const _SessionGate({
    required this.workspaceId,
    required this.keys,
    this.scan,
    required this.currency,
  });

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sessions = ref.watch(tillSessionsEnabledProvider);
    if (!sessions) {
      return TillCounter(
        key: ValueKey('till-$workspaceId'),
        workspaceId: workspaceId,
        keys: keys,
        scan: scan,
        currency: currency,
      );
    }
    return ref
        .watch(tillDrawerProvider(workspaceId))
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => _Notice(
            text: tillProblemText(l10n, e),
            onRetry: () => ref.invalidate(tillDrawerProvider(workspaceId)),
          ),
          data: (tills) {
            final open = [
              for (final t in tills)
                if (t.isOpen && t.active) t,
            ];
            if (open.isEmpty) return _OpenFirst(workspaceId: workspaceId);
            final session = ref.read(tillSessionProvider(workspaceId));
            return ValueListenableBuilder<String?>(
              valueListenable: session.chosenTill,
              builder: (context, chosen, _) {
                final till =
                    open.where((t) => t.id == chosen).firstOrNull ??
                    (open.length == 1 ? open.first : null);
                if (till == null) {
                  return _ChooseTill(
                    tills: open,
                    onPick: (t) => session.chosenTill.value = t.id,
                  );
                }
                return TillCounter(
                  key: ValueKey('till-$workspaceId-${till.id}'),
                  workspaceId: workspaceId,
                  keys: keys,
                  till: till,
                  scan: scan,
                  currency: currency,
                );
              },
            );
          },
        );
  }
}

/// No till is open: the till says so and goes to the drawer to open one.
class _OpenFirst extends ConsumerWidget {
  const _OpenFirst({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Center(
      key: const ValueKey('till-open-first'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.tillDrawerOpenFirstTitle,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const FormGap(),
            Text(l10n.tillDrawerOpenFirstBody, textAlign: TextAlign.center),
            const FormGap(),
            FilledButton(
              key: const ValueKey('till-open-the-till'),
              onPressed: () async {
                await context.push('/till/drawer');
                ref.invalidate(tillDrawerProvider(workspaceId));
              },
              child: Text(l10n.tillDrawerOpenAction),
            ),
          ],
        ),
      ),
    );
  }
}

/// Several tills are open: the cashier says which one this sale is made on.
class _ChooseTill extends StatelessWidget {
  const _ChooseTill({required this.tills, required this.onPick});

  final List<DrawerTill> tills;
  final void Function(DrawerTill) onPick;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('till-choose'),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.tillDrawerChoose,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const FormGap(),
          for (final t in tills)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: FilledButton.tonal(
                key: ValueKey('till-choose-${t.id}'),
                onPressed: () => onPick(t),
                child: Text(t.name),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({
    super.key,
    required this.text,
    this.hint,
    this.onRetry,
    this.detail,
  });

  final String text;
  final String? hint;
  final VoidCallback? onRetry;

  /// #4184 -- what stands behind the notice: the readiness of every operation, with its evidence.
  final Widget? detail;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        // a notice and what stands behind it read as a paragraph, inside whatever measure the till's page has
        constraints: const BoxConstraints(maxWidth: KitMetrics.paragraphMaxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (hint != null) ...[
              const FormGap(),
              Text(hint!, textAlign: TextAlign.center),
            ],
            if (detail != null) ...[const FormGap(), detail!],
            if (onRetry != null) ...[
              const FormGap(),
              FilledButton(
                key: const ValueKey('till-retry'),
                onPressed: onRetry,
                child: Text(context.l10n.tillRetry),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
