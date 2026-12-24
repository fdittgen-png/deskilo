// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/sections_beside.dart';

/// One section of the workspace's settings. Its fields stay mounted while another section is shown, so they keep their
/// drafts and their validation.
class WorkspaceFormGroup extends StatefulWidget {
  const WorkspaceFormGroup({
    required this.id,
    required this.title,
    required this.icon,
    required this.children,
    this.destructive = false,
    this.hasFields = false,
    super.key,
  });

  /// Its name in the page's address and in its keys.
  final String id;
  final String title;
  final IconData icon;
  final List<Widget> children;

  /// Whether what it holds can destroy data: its row is in the colour of an error.
  final bool destructive;

  /// Whether it holds fields of the page's form, so the form's Save belongs under it.
  final bool hasFields;

  /// Validates [form]; the first field that is refused is brought to the reader with its section.
  static bool validate(FormState? form) {
    if (form == null) return false;
    final invalid = form.validateGranularly();
    final first = invalid.firstOrNull;
    final group = first?.context.findAncestorStateOfType<_WorkspaceFormGroupState>();
    if (first != null && group != null) unawaited(group.reveal(first));
    return invalid.isEmpty;
  }

  @override
  State<WorkspaceFormGroup> createState() => _WorkspaceFormGroupState();
}

/// Draws the section and leads the reader to one of its fields.
class _WorkspaceFormGroupState extends State<WorkspaceFormGroup> {
  /// Shows this section and scrolls it to [field].
  Future<void> reveal(FormFieldState<Object?> field) async {
    final duration = motionDuration(context, kThemeAnimationDuration);
    ShowSectionNotification(widget.id).dispatch(context);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !field.mounted) return;
    await Scrollable.ensureVisible(field.context, duration: duration, alignment: 0.1);
  }

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey('workspace-group-${widget.id}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // A section that has the page to itself has its title in the page's bar.
      if (WindowClass.of(context).index >= WindowClass.expanded.index) ...[
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.md),
      ],
      ...widget.children,
    ],
  );
}

/// The sections of the workspace's settings, one form over all of them. The page around them is [builder]'s, which is
/// told the group the reader sees (null on the list of the sections).
class WorkspaceFormSections extends StatelessWidget {
  const WorkspaceFormSections({required this.groups, required this.builder, super.key});

  final List<WorkspaceFormGroup> groups;
  final Widget Function(BuildContext context, SectionsView view, WorkspaceFormGroup? shown) builder;

  @override
  Widget build(BuildContext context) => AddressedSections(
    id: 'workspace',
    sections: [
      for (final g in groups)
        BesideSection(id: g.id, title: g.title, icon: g.icon, destructive: g.destructive, child: g),
    ],
    builder: (context, view) => builder(context, view, groups.where((g) => g.id == view.shown).firstOrNull),
  );
}

/// The foot of the settings: the form's one Save. It stands under a section with fields and, as long as something is
/// [unsaved], under every other place of the page; it can be pressed only when there is something to save.
class WorkspaceSettingsSaveBar extends StatelessWidget {
  const WorkspaceSettingsSaveBar({
    required this.busy,
    required this.underFields,
    required this.unsaved,
    required this.changes,
    required this.onSave,
    super.key,
  });

  final bool busy;

  /// Whether the section shown holds fields of the form.
  final bool underFields;

  /// Whether the form holds something that is not saved, read anew with each of [changes].
  final bool Function() unsaved;
  final Listenable changes;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final dirty = unsaved();
      // The page's content still ends above the system's bar.
      if (!underFields && !dirty) return const SafeArea(top: false, child: SizedBox.shrink());
      return Material(
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: AppSpacing.gutterAll,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('workspaceSettingsSave'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: busy || !dirty
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        onSave();
                      },
                icon: Icon(busy ? Icons.hourglass_top : Icons.save_outlined),
                label: Text(context.l10n.commonSave),
              ),
            ),
          ),
        ),
      );
    },
  );
}
