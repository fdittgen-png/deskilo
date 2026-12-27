// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a service asks a deposit of its own. The services are the billing's, which knows the workspace, so the app answers
// here (app/session_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether an active service of the business asks a deposit of its own; false until the app wires the services.
final serviceDepositsProvider = FutureProvider.autoDispose<bool>((ref) async => false, name: 'serviceDepositsProvider');
