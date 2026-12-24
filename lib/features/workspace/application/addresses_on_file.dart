// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The e-mail addresses kept for people without an account. Each read is an access the person can see later, so it is
// made for an action somebody asked for, never for a page.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../domain/member.dart';
import '../providers/workspace_providers.dart';

/// The addresses on file of [people], each once; empty when none of them has one, and while the app is being filmed: a
/// mail program would show them.
Future<Set<String>> addressesOnFile(WidgetRef ref, List<Member> people) async {
  if (ref.read(recordingPrivacyProvider)) return const {};
  final repository = ref.read(workspaceRepositoryProvider);
  final addresses = <String>{};
  for (final m in people) {
    final address = (await repository.managedIdentityOf(m.id)).email.trim();
    if (address.isNotEmpty) addresses.add(address);
  }
  return addresses;
}
