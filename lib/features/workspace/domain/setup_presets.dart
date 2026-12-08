// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the quick starts: each preset is a level per process.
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
