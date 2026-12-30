// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date a test business of the person stands on, said on each line of Me that belongs to it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../i18n/app_format.dart';
import '../../time/business_day.dart';
import '../../time/clock.dart';

/// "Date there: 3 Mar 2027" for a business on a chosen date; null for one that has real time.
String? businessDateWords(WidgetRef ref, AppLocalizations l10n, AppFormat format, String businessId) {
  final moment = ref.watch(datedBusinessesProvider)[businessId];
  if (moment == null) return null;
  return l10n.meDateThere(format.dates(DateShape.date).format(businessDateOf(ref.watch(nowOfProvider)(businessId), moment.zone)));
}
