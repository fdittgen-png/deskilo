// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows of a configuration that stay out, one group per reason with the names: read before a configuration is
// applied and after it, and the same for a library configuration, a file and the way between test and real.
import 'package:flutter/material.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/configuration_refusal.dart';
import '../../domain/local_setup.dart';
import '../configuration_words.dart';
import 'local_setup_views.dart';

/// Where the configuration came from, which the sentences name.
enum ConfigurationOrigin { file, template }

/// The sentence for prices or tax rates left out because [r] states two currencies or two countries; null when the
/// server names a row instead.
String? _bothSidesLine(AppLocalizations l10n, ConfigurationRefusal r, ConfigurationOrigin origin) {
  if (!r.statesBothSides) return null;
  final file = origin == ConfigurationOrigin.file;
  return switch (r.code) {
    ConfigurationRefusalCode.currency =>
      file
          ? l10n.configurationRefusedPricesFile(r.source, r.target)
          : l10n.configurationRefusedPricesTemplate(r.source, r.target),
    ConfigurationRefusalCode.country => (file ? l10n.configurationRefusedTaxFile : l10n.configurationRefusedTaxTemplate)(
      localizedCountryName(l10n, r.source),
      localizedCountryName(l10n, r.target),
    ),
    _ => null,
  };
}

/// What stays out by reason, and what is still to be done, each line with the way to its page where [onOpen] takes it.
class ConfigurationLeftList extends StatelessWidget {
  const ConfigurationLeftList({
    super.key,
    required this.refused,
    required this.origin,
    this.needs = const [],
    this.onOpen,
  });

  /// What the server left out, or would leave out.
  final List<ConfigurationRefusal> refused;

  /// Where the configuration came from.
  final ConfigurationOrigin origin;

  /// What a person still has to say here.
  final List<LocalSlot> needs;

  /// Goes to a page; null before the configuration is applied, when there is nothing to complete yet.
  final ValueChanged<String>? onOpen;

  /// One line, with the way to [route] where there is something to do.
  Widget _line(BuildContext context, String text, {String? route}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: route == null || onOpen == null
        ? Text(text)
        : Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(text),
              TextButton(
                key: ValueKey('configuration-left-open-$route'),
                onPressed: () => onOpen!(route),
                child: Text(context.l10n.localSlotOpen),
              ),
            ],
          ),
  );

  /// What stands over a group of lines.
  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  /// The groups of [rows], one per reason with the names.
  List<Widget> _groups(BuildContext context, Iterable<ConfigurationRefusal> rows) {
    final l10n = context.l10n;
    return [
      for (final MapEntry(key: code, value: named) in ConfigurationRefusal.byReason([...rows]).entries) ...[
        _title(context, configurationReasonTitle(l10n, code)),
        for (final row in configurationLeftRows(l10n, named)) _line(context, row.text, route: row.route),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sentences = <String>{for (final r in refused) ?_bothSidesLine(l10n, r, origin)};
    final rows = refused.where((r) => _bothSidesLine(l10n, r, origin) == null);
    final toDo = rows.where((r) => r.isToDo);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in sentences) _line(context, s),
        ..._groups(context, rows.where((r) => !r.isToDo)),
        // where nothing was refused the notice itself is called so
        if (needs.isNotEmpty && refused.any((r) => !r.isToDo)) _title(context, l10n.configurationStillToDo),
        for (final s in needs) _line(context, localSlotLabel(l10n, s), route: s.route),
        ..._groups(context, toDo),
      ],
    );
  }
}
