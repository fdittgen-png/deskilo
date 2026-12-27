// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a restored file or an applied template left out, said where the result is shown: one group per reason with the
// names of the rows, then what is still to be done here, each with the way to its page.
import 'package:flutter/material.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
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

/// Says what [refused] left out and which [needs] are still to be done here, and waits for the person to read it;
/// nothing when there is neither. Returns the page the person chose to go to, or null.
Future<String?> showConfigurationRefusals(
  BuildContext context,
  List<ConfigurationRefusal> refused,
  ConfigurationOrigin origin, {
  List<LocalSlot> needs = const [],
}) async {
  if (refused.isEmpty && needs.isEmpty) return null;
  return showAppDialog<String>(
    context: context,
    builder: (_) => _ConfigurationResultDialog(refused: refused, origin: origin, needs: needs),
  );
}

/// The answer after a configuration arrived: what stayed out by reason, and what is still to be done.
class _ConfigurationResultDialog extends StatelessWidget {
  const _ConfigurationResultDialog({required this.refused, required this.origin, required this.needs});

  final List<ConfigurationRefusal> refused;
  final ConfigurationOrigin origin;
  final List<LocalSlot> needs;

  /// One line, with the way to [route] where there is something to do.
  Widget _line(BuildContext context, String text, {String? route}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: route == null
        ? Text(text)
        : Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(text),
              TextButton(
                key: ValueKey('configuration-left-open-$route'),
                onPressed: () => Navigator.of(context).pop(route),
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sentences = <String>{for (final r in refused) ?_bothSidesLine(l10n, r, origin)};
    final byReason = ConfigurationRefusal.byReason([
      for (final r in refused)
        if (_bothSidesLine(l10n, r, origin) == null) r,
    ]);
    return AlertDialog(
      key: const Key('configurationRefusals'),
      scrollable: true,
      title: Text(refused.isEmpty ? l10n.configurationStillToDo : l10n.configurationRefusedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in sentences) _line(context, s),
          for (final MapEntry(key: code, value: rows) in byReason.entries) ...[
            _title(context, configurationReasonTitle(l10n, code)),
            for (final row in configurationLeftRows(l10n, rows)) _line(context, row.text, route: row.route),
          ],
          if (needs.isNotEmpty) ...[
            if (refused.isNotEmpty) _title(context, l10n.configurationStillToDo),
            for (final s in needs) _line(context, localSlotLabel(l10n, s), route: s.route),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('configurationRefusalsOk'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
