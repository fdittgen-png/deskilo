// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4910 -- a form sheet reads and saves through its own scope, never through
// the page that opened it.
//
// The page under an open task may be built again while the task is open (a
// window that changes size moves the page into another shell). A sheet whose
// builder, `validate` or `onSubmit` closed over that page's `WidgetRef` then
// fails at its next `ref.read`: the panel turns into a broken part and the save
// is lost with what was typed. [showScopedFormSheet] hands the sheet a ref of
// its own, which lives as long as the sheet does.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'adaptive/task_surface.dart';
import 'form_kit.dart';

/// Opens the [AppFormSheet] that [sheet] builds as a standard task, like
/// [showAppFormSheet], and gives [sheet] the sheet's own [WidgetRef].
///
/// Name the parameter `ref`: every read, save and invalidation in the sheet's
/// builder, `validate` and `onSubmit` then goes through the sheet, and a page
/// rebuilt under it cannot break them. [sheet] runs once, when the sheet first
/// builds, as the sheet given to [showAppFormSheet] is made once. True when it
/// was submitted. [size] chooses the container; a form is a standard task.
///
/// #4943 -- `ref.context` is the sheet's own context, mounted while the sheet
/// is open: guard a save, show a message or navigate through it, never
/// through the page's `context`. A format or a string the sheet needs is read
/// into a local before it opens.
Future<bool> showScopedFormSheet(
  BuildContext context,
  AppFormSheet Function(WidgetRef ref) sheet, {
  TaskSize size = TaskSize.standard,
}) async =>
    await showTask<bool>(
      context,
      size: size,
      builder: (_) => _ScopedFormSheet(sheet),
    ) ??
    false;

/// Holds the sheet and the ref it was made with for the life of the task.
class _ScopedFormSheet extends ConsumerStatefulWidget {
  const _ScopedFormSheet(this.sheet);

  final AppFormSheet Function(WidgetRef ref) sheet;

  @override
  ConsumerState<_ScopedFormSheet> createState() => _ScopedFormSheetState();
}

class _ScopedFormSheetState extends ConsumerState<_ScopedFormSheet> {
  late final AppFormSheet _sheet = widget.sheet(ref);

  @override
  Widget build(BuildContext context) => _sheet;
}
