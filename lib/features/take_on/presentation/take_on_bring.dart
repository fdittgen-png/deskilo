// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way of a file from the person's device to the server, the same from the card of a kind and from the page of a file
// that is chosen again.
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_drop.dart';
import '../../../core/files/file_picker.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../stock/providers/workspace_units_providers.dart';
import '../application/take_on_choice.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_workbook.dart';
import '../providers/take_on_providers.dart';
import 'take_on_file_task.dart';
import 'take_on_texts.dart';

/// What the buttons of a zone call: to choose a file, and to take the example, null where there is none.
typedef TakeOnWays = ({Future<void> Function() choose, Future<void> Function()? example});

/// A part of a page that brings a file of one [kind]: a file can be dropped on it, and its [builder] gets what a button
/// calls to choose one or to take the example. Once the file is handed over, [onHandedOver] hears the id it has on the server.
class TakeOnBringZone extends ConsumerWidget {
  /// The zone for files of [kind] for the business [workspaceId].
  const TakeOnBringZone({
    required this.kind,
    required this.workspaceId,
    required this.onHandedOver,
    required this.builder,
    super.key,
  });

  /// What a file brings.
  final TakeOnKind kind;

  /// The id of the business.
  final String workspaceId;

  /// Hears the id of a file that was handed over.
  final Future<void> Function(String id) onHandedOver;

  /// Builds what the zone holds.
  final Widget Function(TakeOnWays ways) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final example = ref.watch(takeOnExampleProvider);
    return FileDropZone(
      typeGroup: takeOnFileTypes,
      wrongKindMessage: context.l10n.takeOnNoTable,
      onFile: (file) => _bring(context, ref, _read(context, ref, file)),
      child: builder((
        choose: () => _bring(context, ref, _pick(context, ref)),
        example: example == null ? null : () => _bring(context, ref, _example(context, ref, example)),
      )),
    );
  }

  /// Builds the example of this kind as a workbook and reads it as a file the person chose. Null when the page is gone,
  /// or when it could not be built, which is said.
  Future<TakeOnChoice?> _example(BuildContext context, WidgetRef ref, TakeOnExample example) async {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    XFile? file;
    await runGuarded(
      context,
      domain: 'take_on',
      message: 'the example was not built',
      errorText: l10n.takeOnTemplateFailed,
      action: () async {
        final columns = await takeOnWords(l10n, locale: locale, units: await pickableUnitsOf(ref, workspaceId));
        final lines = await example(workspaceId, kind, l10n.localeName);
        final name = '${l10n.takeOnExampleFile(takeOnKindText(l10n, kind))}.xlsx';
        final bytes = takeOnExample(kind, lines, takeOnFileWords(l10n, kind, columns));
        // a file made in memory takes its name from its path on a desktop and from its name in a browser
        file = XFile.fromData(Uint8List.fromList(bytes), name: name, path: name);
      },
    );
    final made = file;
    return made == null || !context.mounted ? null : _read(context, ref, made);
  }

  /// Lets the person choose a file of this kind, and reads it. Null when none was chosen.
  Future<TakeOnChoice?> _pick(BuildContext context, WidgetRef ref) async {
    final file = await ref.read(filePickerProvider)(takeOnFileTypes);
    return file == null || !context.mounted ? null : _read(context, ref, file);
  }

  /// Reads [file], picked or dropped, in the person's language and format and with the units of the business. Null when
  /// the page is gone, or when something other than the file went wrong, which is said.
  Future<TakeOnChoice?> _read(BuildContext context, WidgetRef ref, XFile file) async {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final chooser = ref.read(takeOnChooserProvider);
    TakeOnChoice? choice;
    await runGuarded(
      context,
      domain: 'take_on',
      message: 'a chosen file was not read',
      errorText: l10n.fileReadRefusedUnreadable,
      action: () async {
        final words = await takeOnWords(l10n, locale: locale, units: await pickableUnitsOf(ref, workspaceId));
        choice = await chooser.read(file, kind, words);
      },
    );
    return context.mounted ? choice : null;
  }

  /// Shows what [reading] answers about the chosen file, and passes its id on once it is handed over.
  Future<void> _bring(BuildContext context, WidgetRef ref, Future<TakeOnChoice?> reading) async {
    final choice = await reading;
    if (choice == null || !context.mounted) return;
    final id = await showTakeOnFileTask(
      context,
      kind: kind,
      workspaceId: workspaceId,
      first: choice,
      chooseOther: () async => context.mounted ? _pick(context, ref) : null,
    );
    if (id != null && context.mounted) await onHandedOver(id);
  }
}
