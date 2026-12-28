// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../directory/domain/messenger.dart';
import '../../directory/presentation/messenger/whatsapp_handover_sheet.dart';
import '../../profile/domain/profile.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';

/// *Chat on WhatsApp* with a member met in the directory, on their page or in their short profile: the sheet that shows what
/// goes along, without a quotation, because there is no conversation yet and none is made by this. Nothing without a [profile].
Future<void> chatOnWhatsapp(BuildContext context, WidgetRef ref, Profile? profile, String name) async {
  if (profile == null) return;
  final business = ref.read(currentWorkspaceProvider).value?.name ?? '';
  await showWhatsappHandoverSheet(
    context,
    entry: profile.whatsappEntry,
    who: name,
    along: (about: business.isEmpty ? '' : context.l10n.whatsappHandoverAboutPlace(business), messages: const [], link: ''),
    fresh: (_) => _numberNow(ref, profile.id),
  );
}

/// The number of [user] as the members of the business see it now; theirsMissing when it is hidden, gone or switched off, and
/// null when nobody can say.
Future<WhatsappHandover?> _numberNow(WidgetRef ref, String user) async {
  try {
    if (!ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration)) {
      return const WhatsappHandover(WhatsappState.off);
    }
    final number = (await ref.refresh(memberProfilesProvider.future))[user]?.whatsapp ?? '';
    return WhatsappHandover(number.isEmpty ? WhatsappState.theirsMissing : WhatsappState.ready, number: number);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('members', 'whatsapp number not confirmed', error: e.runtimeType, stackTrace: st);
    return null;
  }
}
