// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the quick starts: each preset is a level per process and the additions
// it switches on beside them.
import 'setup_addition.dart';
import 'setup_level.dart';
import 'setup_process.dart';

/// The quick starts (ADR 0047 §3).
enum SetupPreset { essentiel, standard, complet }

/// Each preset's levels.
const Map<SetupPreset, SetupLevelVector> setupPresets = {
  SetupPreset.essentiel: {
    SetupProcess.bookings: 'simple',
    SetupProcess.community: 'basic',
    SetupProcess.money: 'statements',
    SetupProcess.payments: 'off',
    SetupProcess.tax: 'none',
    SetupProcess.purchases: 'none',
    SetupProcess.presentation: 'basic',
    SetupProcess.operations: 'basic',
    SetupProcess.assistant: 'off',
  },
  SetupPreset.standard: {
    SetupProcess.bookings: 'resources',
    SetupProcess.community: 'organised',
    SetupProcess.money: 'invoices',
    SetupProcess.payments: 'off',
    SetupProcess.tax: 'none',
    SetupProcess.purchases: 'expenses',
    SetupProcess.presentation: 'branded',
    SetupProcess.operations: 'insight',
    SetupProcess.assistant: 'off',
  },
  SetupPreset.complet: {
    SetupProcess.bookings: 'measured',
    SetupProcess.community: 'organised',
    SetupProcess.money: 'invoices',
    SetupProcess.payments: 'online',
    SetupProcess.tax: 'books',
    SetupProcess.purchases: 'full',
    SetupProcess.presentation: 'public',
    SetupProcess.operations: 'advanced',
    SetupProcess.assistant: 'off',
  },
};

/// The additions each preset switches on beside its levels. One it does not name is left as it is.
const Map<SetupPreset, Set<String>> setupPresetAdditions = {
  SetupPreset.essentiel: {},
  SetupPreset.standard: {
    'payment_reminders',
    'carnets',
    'guest_passes',
    'report_design',
    'member_invoices',
  },
  SetupPreset.complet: {
    'payment_reminders',
    'carnets',
    'guest_passes',
    'report_design',
    'member_invoices',
    'door_tablet',
    'stock',
    'sites',
    'client_records',
    'staff',
  },
};

/// What a quick start sets: a level per process, and the additions it switches on.
typedef SetupQuickStart = ({SetupLevelVector levels, Set<String> additions});

/// What [preset] sets in this business. One that books no places ([booksPlaces] false) keeps its bookings at `none`
/// and gets none of the additions that are [SetupAddition.forPlaces]: a salon is not turned into a coworking space.
SetupQuickStart setupQuickStart(SetupPreset preset, {required bool booksPlaces}) => (
  levels: {...setupPresets[preset]!, if (!booksPlaces) SetupProcess.bookings: 'none'},
  additions: {
    for (final a in setupAdditions)
      if (setupPresetAdditions[preset]!.contains(a.id) && (booksPlaces || !a.forPlaces)) a.id,
  },
);
