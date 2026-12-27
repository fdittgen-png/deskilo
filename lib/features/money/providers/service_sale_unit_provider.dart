// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4546 -- the unit a service is sold in, as the service's own value: read for its editor and saved from it. The composition root wires both
// to the stock's units command (the money feature never imports the stock); with nothing wired the editor shows no such field.
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _ServiceUnitKey = ({String workspaceId, String serviceId});

/// The sale unit the service states itself; '' when it states none (it follows its group, or has none).
final serviceSaleUnitProvider = FutureProvider.autoDispose.family<String, _ServiceUnitKey>((ref, key) async => '', name: 'serviceSaleUnitProvider');

/// Gives the service [unit] as its own sale unit; the empty unit gives it back to the group's.
typedef ServiceSaleUnitSaver = Future<void> Function({required String workspaceId, required String serviceId, required String unit});

final serviceSaleUnitSaverProvider = Provider<ServiceSaleUnitSaver?>((ref) => null);
