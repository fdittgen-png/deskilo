// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/domain/floor_plan_rules.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/presentation/widgets/resource_fields.dart';
import '../../../plan/providers/accessory_providers.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import 'placement_problem.dart';
export '../../../plan/presentation/widgets/resource_placement.dart'
    show
        chooseAreaKind,
        chooseNewResource,
        placeParkingArea,
        placeResource,
        resourceFlagsOf;

/// One seat's properties (#1216, extracted from the level canvas).
///
/// It is the longest sheet in the editor — name, sitting direction,
/// chair, the workspace accessory catalogue, the chair's NFC tag and
/// the maintenance block — and it has nothing to do with drawing on a
/// grid, which is what the screen it used to live in is about.
Future<void> showSeatPropertiesSheet(
  BuildContext context,
  WidgetRef ref, {
  required String levelId,
  required FloorPlan plan,
  required Seat seat,
}) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  // #168: the seat's equipment comes from the workspace accessory
  // catalog (active entries, catalog order), not a hard-coded list.
  final catalog = await ref.read(accessoriesProvider().future);
  final assignments = await ref.read(seatAccessoriesProvider.future);
  // #2631 — the charger of an EV parking slot.
  final resource = await loadResourceDraft(ref, seat);
  if (!context.mounted) return;
  final initialAccessories = assignments[seat.id] ?? const <String>{};
  final selectedAccessories = {...initialAccessories};
  final currency =
      appFormatOf(context).moneyIn(workspace?.currencyCode);

  final name = TextEditingController(text: seat.name);
  final chair = TextEditingController(text: seat.chair);
  // #585 — the chair's NFC/RFID tag. The field takes a typed/pasted
  // uid on any platform; the Read button fills it from a live tap
  // where the device can (Android with NFC on).
  final nfcUid = TextEditingController(text: seat.nfcUid ?? '');
  final nfcReader = ref.read(nfcUidReaderProvider);
  // #604: the whole chair-tag block rides the nfcSeatTags flag.
  final seatTagsOn = ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.nfcSeatTags);
  final nfcReady = seatTagsOn && await nfcReader.isAvailable();
  if (!context.mounted) return;
  // #2631 — a plain seat has its own slot only where rooms or parking exist.
  final slotsOn = ref.read(enabledFeaturesSyncProvider).any((f) =>
      f == WorkspaceFeature.meetingRooms || f == WorkspaceFeature.parking);
  var orientation = seat.orientation;
  var blocked = seat.isBlockedAt(ref.read(clockProvider).now());

  final saved = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: StatefulBuilder(
        builder: (context, setSheetState) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                switch (seat.resourceKind) {
                  ResourceKind.room => l10n.reserveMeetingRoom,
                  ResourceKind.parking => l10n.editorParkingSlotProperties,
                  ResourceKind.seat => l10n.editorSeatProperties,
                },
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                key: const ValueKey('editor-seat-name'),
                controller: name,
                label: l10n.editorSeatNameLabel,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.editorOrientationLabel),
              // #1216 — four bare arrows say nothing about what "up"
              // means. It is the direction on the PLAN, the same one
              // the canvas is drawn in, which is the one fact the
              // reader needs to pick the right arrow first time.
              Text(
                l10n.editorOrientationHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: AppSpacing.xs),
              AppSegmentedChoice<SeatOrientation>(
                key: const ValueKey('editor-seat-orientation'),
                choices: _orientationChoices(l10n),
                selected: orientation,
                onSelected: (o) => setSheetState(() => orientation = o),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                key: const ValueKey('editor-seat-chair'),
                controller: chair,
                label: l10n.editorChairLabel,
              ),
              const SizedBox(height: AppSpacing.md),
              ResourceFields(
                seat: seat,
                draft: resource,
                showSlot: slotsOn,
                catalog: catalog,
                accessoryLabel: (a) => accessoryChoiceLabel(a,
                    a.supplementCents > 0 ? currency.formatMinor(a.supplementCents) : null),
              ),
              Text(l10n.accessoriesTitle),
              const SizedBox(height: AppSpacing.xs),
              // #1216 — a link, not an instruction. Telling somebody
              // where to go and making them walk there themselves is
              // two taps and a memory of the sentence; this is one
              // tap, and the sheet closes behind it.
              if (catalog.isEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('seat-add-accessories'),
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      unawaited(context.push(Routes.accessories));
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(
                      l10n.editorNoAccessoriesAction,
                    ),
                  ),
                )
              else
                AppFilterChips<String>(
                  key: const ValueKey('seat-properties-sheet-accessories'),
                  choices: [
                    for (final accessory in catalog)
                      AppChoice(
                        value: accessory.id,
                        key: ValueKey('seat-properties-sheet-filter-chip-${accessory.id}'),
                        label: accessoryChoiceLabel(
                            accessory,
                            accessory.supplementCents > 0
                                ? currency.formatMinor(accessory.supplementCents)
                                : null),
                      ),
                  ],
                  selected: selectedAccessories,
                  onToggled: (id) => setSheetState(() => _toggle(selectedAccessories, id)),
                ),
              const SizedBox(height: AppSpacing.md),
              // #585 — a physical tag on the chair resolves to this
              // seat like its printed QR card (#604: flag-gated).
              if (seatTagsOn)
              TextField(
                key: const ValueKey('editor-seat-nfc'),
                controller: nfcUid,
                decoration: InputDecoration(
                  labelText:
                      l10n.editorSeatNfcLabel,
                  helperText: l10n.editorSeatNfcHelp,
                  suffixIcon: nfcReady
                      ? IconButton(
                          key: const ValueKey('editor-seat-nfc-read'),
                          tooltip: l10n.editorSeatNfcRead,
                          icon: const Icon(Icons.nfc),
                          onPressed: () async {
                            final ok = await nfcReader.startRead(
                              onUid: (uid) {
                                nfcUid.text = uid;
                                unawaited(nfcReader.stop());
                              },
                            );
                            if (!ok && context.mounted) {
                              AppSnack.error(
                                context,
                                l10n.editorSeatNfcReadFailed,
                              );
                            }
                          },
                        )
                      : null,
                ),
              ),
              AppSwitchRow(
                key: ValueKey('seat-properties-sheet-editor-blocked-label-$levelId'),
                title: l10n.editorBlockedLabel,
                value: blocked,
                onChanged: (v) => setSheetState(() => blocked = v),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: ValueKey('seat-properties-sheet-save-$levelId'),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.commonSave),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (saved != true) return;
  if (!context.mounted) return;
  await _persistSeat(
    ref,
    context,
    plan: plan,
    seat: seat,
    form: (
      name: name.text,
      chair: chair.text,
      nfc: nfcUid.text,
      orientation: orientation,
      blocked: blocked,
      resource: resource,
      accessories: selectedAccessories,
      initialAccessories: initialAccessories,
    ),
  );
}

/// The four sitting directions, each an arrow named for a screen reader.
List<AppChoice<SeatOrientation>> _orientationChoices(AppLocalizations l10n) => [
  for (final (o, icon, label) in [
    (SeatOrientation.n, Icons.arrow_upward, l10n.editorOrientationUp),
    (SeatOrientation.e, Icons.arrow_forward, l10n.editorOrientationRight),
    (SeatOrientation.s, Icons.arrow_downward, l10n.editorOrientationDown),
    (SeatOrientation.w, Icons.arrow_back, l10n.editorOrientationLeft),
  ])
    AppChoice(value: o, icon: icon, label: label, key: ValueKey('editor-seat-orientation-${o.name}')),
];

/// [id] in [chosen] or not, the other way round.
void _toggle(Set<String> chosen, String id) {
  if (!chosen.remove(id)) chosen.add(id);
}

typedef _SeatForm = ({
  String name,
  String chair,
  String nfc,
  SeatOrientation orientation,
  bool blocked,
  ResourceDraft resource,
  Set<String> accessories,
  Set<String> initialAccessories,
});

/// Writes what the sheet collected (extracted from [showSeatPropertiesSheet],
/// #2631, which carried both the form and its persistence).
Future<void> _persistSeat(
  WidgetRef ref,
  BuildContext context, {
  required FloorPlan plan,
  required Seat seat,
  required _SeatForm form,
}) async {
  final l10n = context.l10n;
  final resource = form.resource;
  final levelId = plan.levelId;
  final selectedAccessories = form.accessories;
  final initialAccessories = form.initialAccessories;
  if (resource.wantsCharger && resource.powerKw == null) {
    if (context.mounted) AppSnack.error(context, l10n.editorChargerInvalid);
    return;
  }

  // #168: `seat.amenities` is intentionally NOT written anymore — the
  // seat_accessories joins are the write path for seat equipment.
  // #585 — mirror the server normalization: lowercase hex, no
  // separators; empty clears the tag.
  final tag = form.nfc.toLowerCase().replaceAll(
        RegExp('[^0-9a-f]'), '');
  final updated = seat.copyWith(
    name: form.name.trim().isEmpty ? seat.name : form.name.trim(),
    chair: form.chair.trim(),
    orientation: form.orientation,
    blockedFrom: form.blocked ? (seat.blockedFrom ?? ref.read(clockProvider).now()) : null,
    blockedTo: form.blocked ? seat.blockedTo : null,
    nfcUid: tag.isEmpty ? null : tag,
    // #2631 — the resource's own slot, a room's capacity, a slot's kind.
    slotMinutes: resource.slotMinutes,
    capacity: seat.resourceKind == ResourceKind.room
        ? resource.capacityValue
        : seat.capacity,
    parkingKind: resource.parkingKind,
  );
  final problem = validateSeatInPlan(plan, updated);
  if (problem != null) {
    if (context.mounted) showPlacementProblem(context, problem);
    return;
  }
  try {
    await saveResourceDraft(
      ref,
      seat: seat,
      draft: resource,
      updateSeat: () => ref.read(floorPlanRepositoryProvider).updateSeat(updated),
    );
  } on PostgrestException catch (e, st) {
    // The partial unique index (0114): one tag, one chair.
    if (e.message.contains('seats_nfc_uid_unique')) {
      TraceLogger.instance.error('editor', 'nfc tag already linked',
          error: e, stackTrace: st);
      if (context.mounted) {
        AppSnack.error(
          context,
          l10n.editorSeatNfcDuplicate,
        );
      }
      return;
    }
    rethrow;
  }
  final accessoriesChanged =
      selectedAccessories.length != initialAccessories.length ||
          !selectedAccessories.containsAll(initialAccessories);
  if (accessoriesChanged) {
    await ref
        .read(accessoryRepositoryProvider)
        .setSeatAccessories(seat.id, selectedAccessories);
    ref.invalidate(seatAccessoriesProvider);
  }
  ref.invalidate(floorPlanProvider(levelId));
}
