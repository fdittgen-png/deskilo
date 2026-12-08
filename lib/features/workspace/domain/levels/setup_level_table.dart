// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- every process's levels, in the guide's order: one small data file per process.
import '../setup_level.dart';
import '../setup_process.dart';
import 'assistant_levels.dart';
import 'bookings_levels.dart';
import 'community_levels.dart';
import 'money_levels.dart';
import 'operations_levels.dart';
import 'payments_levels.dart';
import 'presentation_levels.dart';
import 'purchases_levels.dart';
import 'tax_levels.dart';

/// Every process's levels, lowest first. The first level of a process that can be switched off entirely adds nothing.
const Map<SetupProcess, List<SetupLevel>> setupLevels = {
  SetupProcess.bookings: bookingsLevels,
  SetupProcess.community: communityLevels,
  SetupProcess.money: moneyLevels,
  SetupProcess.payments: paymentsLevels,
  SetupProcess.tax: taxLevels,
  SetupProcess.purchases: purchasesLevels,
  SetupProcess.presentation: presentationLevels,
  SetupProcess.operations: operationsLevels,
  SetupProcess.assistant: assistantLevels,
};
