// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business created with everything its owner answered: one request on a server that knows it, and on an older one the
// creation followed by the commands that server has.
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/data/server_names.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/business_start.dart';
import '../domain/setup_journey.dart';
import 'supabase_business_kind_repository.dart';
import 'supabase_local_setup_repository.dart';

/// Sends what a new business starts with to the server behind [client].
class SupabaseBusinessStart {
  const SupabaseBusinessStart(this.client);

  final SupabaseClient client;

  /// Creates the business of [creation] (the parameters of the creation that are not part of the start) with [start].
  /// Null from a server that does not know the one request yet; [BusinessStartProfileChanged] when the kind's profile
  /// is no longer the one the owner read. Nothing exists after a refusal.
  Future<String?> create(Map<String, Object?> creation, BusinessStart start) async {
    try {
      final answer = await client.rpc<Object?>('create_business_v1', params: {
        ...creation,
        'p_kind': start.kindJson(),
        'p_setup': start.setupJson(),
        'p_tax': start.tax?.toJson(),
      });
      final r = JsonReader.of(answer, context: 'create_business_v1');
      final leftOff = r.strings('left_off');
      if (leftOff.isNotEmpty) TraceLogger.instance.log(TraceLevel.info, 'workspace', 'left off for this country: ${leftOff.join(', ')}');
      return r.string('workspace_id');
    } on Object catch (e, st) {
      if (serverErrorCode(e) == PgCode.pgrstFunctionNotFound) {
        TraceLogger.instance.log(TraceLevel.info, 'workspace', 'create_business_v1: not on this server, the business is made step by step');
        return null;
      }
      if (_profileChanged(e)) Error.throwWithStackTrace(const BusinessStartProfileChanged(), st);
      rethrow;
    }
  }

  /// Whether [error] says that the kind's profile changed since it was read.
  static bool _profileChanged(Object error) {
    if (serverErrorCode(error) != DkCode.dkx11) return false;
    try {
      return switch (jsonDecode(serverErrorDetails(error) ?? '')) {
        {'problem': 'profile_changed'} => true,
        _ => false,
      };
    } on FormatException catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'a refusal without a readable detail', error: e, stackTrace: st);
      return false;
    }
  }

  /// Gives [workspaceId], just created by an older server, what of [start] that server can write; [confirmRegime] stores
  /// the place in VAT. A step that fails leaves the business as it is: the trace tells it and the guide shows it open.
  Future<void> finish(
    String workspaceId,
    BusinessStart start, {
    required String requestId,
    required Future<void> Function(String wire) confirmRegime,
  }) async {
    await _step('its kind', () async {
      final applied = await SupabaseBusinessKindRepository(client).applyKind(
        workspaceId,
        requestId: requestId,
        reviewed: start.kind,
        flags: start.flags,
        expected: const {},
        shopType: start.shopType,
      );
      if (applied.refusal.isNotEmpty) TraceLogger.instance.warn('workspace', 'a new business without its kind: ${applied.refusal}');
    });
    if (start.setup case final SetupProfile setup) {
      await _step('its answers', () => SupabaseLocalSetupRepository(client).saveSetupJourney(
        workspaceId,
        answers: setup.answers,
        levels: setup.levels,
        expectedVersion: null,
        requestId: requestId,
        provenance: setup.provenance,
      ));
    }
    if (start.tax case final BusinessStartTax tax) {
      await _step('its place in VAT', () => confirmRegime(vatRegimeWire(tax.regime)));
      if (tax.rates.isNotEmpty) await _step('its rates', () => _firstRates(workspaceId, tax));
    }
  }

  /// Stores the rates of [tax] in a business that has none yet: the same creation sent again must not add them twice.
  Future<void> _firstRates(String workspaceId, BusinessStartTax tax) async {
    final there = await client.from(ServerTable.vatRates).select('id').eq('workspace_id', workspaceId).limit(1);
    if (there.isNotEmpty) return;
    await client.rpc<void>(ServerRpc.setVatRates, params: {'p_workspace_id': workspaceId, 'p_rates': tax.toJson()['rates']});
  }

  /// Runs [write], the step of a creation called [what]; a failure is told in the trace and stops nothing.
  Future<void> _step(String what, Future<void> Function() write) async {
    try {
      await write();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('workspace', 'a new business without $what', error: e, stackTrace: st);
    }
  }
}
