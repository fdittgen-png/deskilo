// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which activity a service belongs to, for the words a page says where that one service is in view. A word is never worth
// waiting for: while the services or their categories load, and when they could not be read, no activity is known and the
// business's own word stands.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/lexicon.dart';
import '../domain/service_category.dart';
import '../domain/service_item.dart';
import 'money_providers.dart' show allServicesProvider;
import 'service_activity_provider.dart';
import 'service_category_providers.dart';

/// The activities of a business by the services in them.
class ServiceActivityWords {
  const ServiceActivityWords._(this._ofService, this._ofName);

  /// None known.
  static const none = ServiceActivityWords._({}, {});

  /// Reads them from the [services] and the [categories]; [business] says the words of a kind.
  factory ServiceActivityWords.of(
    List<ServiceItem> services,
    List<ServiceCategory> categories,
    ServiceActivityBusiness business,
  ) {
    // a retired category still speaks for the services that hold it
    final words = {
      for (final c in categories)
        if (c.isActivity)
          c.id: ActivityWords(
            own: c.activity.words,
            kind: switch (c.activity.variant) {
              final variant? => (l10n, key) => business.kindWord(l10n, variant, key),
              null => null,
            },
          ),
    };
    final ofName = <String, ActivityWords?>{};
    for (final s in services) {
      final its = words[s.categoryId];
      ofName[s.name] = !ofName.containsKey(s.name) || identical(ofName[s.name], its) ? its : null;
    }
    return ServiceActivityWords._({for (final s in services) s.id: ?words[s.categoryId]}, ofName);
  }

  final Map<String, ActivityWords> _ofService;
  final Map<String, ActivityWords?> _ofName;

  /// The activity of the service [id]; null for none and for one not known.
  ActivityWords? of(String? id) => _ofService[id];

  /// The activity of the service called [name], for a page that is told a session's service by its name alone; null where
  /// services of that name are in different activities.
  ActivityWords? named(String name) => _ofName[name];

  /// The one activity all the services [ids] belong to; null where they are mixed, or there are none.
  ActivityWords? ofAll(Iterable<String> ids) {
    final all = {for (final id in ids) of(id)};
    return all.length == 1 ? all.single : null;
  }
}

/// The activities of the open business [workspaceId], read once for every page that asks.
final serviceActivityWordsProvider = Provider.autoDispose.family<ServiceActivityWords, String>((ref, workspaceId) {
  final business = ref.watch(serviceActivityBusinessProvider(workspaceId));
  // a business that gives no sessions has no activities, and nothing is read for them
  if (business == null) return ServiceActivityWords.none;
  final categories = ref.watch(serviceCategoriesProvider(workspaceId)).value;
  if (categories == null || !categories.any((c) => c.isActivity)) return ServiceActivityWords.none;
  final services = ref.watch(allServicesProvider).value;
  return services == null ? ServiceActivityWords.none : ServiceActivityWords.of(services, categories, business);
});
