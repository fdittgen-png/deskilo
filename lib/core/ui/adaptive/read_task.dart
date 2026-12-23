// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sheet that has something to read before it can be filled in. It opens on the tap: the title stands at once, quiet
// lines hold the place of what is read, and a read that fails or takes too long says so inside the sheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

import '../../theme/app_spacing.dart';
import '../async_read_body.dart';
import '../kit/skeleton.dart';
import 'task_surface.dart';

/// Opens a task under [title] in the first frame, asks every one of [reads] at the same time, and shows [builder] once
/// all of them have answered. Resolves with what the task pops, as [showTask] does; a second tap opens and reads nothing.
///
/// [builder] takes the answers from its ref (`ref.read(provider).requireValue`). What it builds keeps the text fields of
/// the form in a state of its own, so they exist only while the form is shown. The reads belong to the sheet: closed
/// while they run, nothing listens to them any more.
///
/// [ownFrame]: what [builder] makes has a title, a margin and buttons of its own (an `AppFormSheet`); the frame of this
/// task then stands only while it reads.
///
/// Try again repeats only what failed. Once the form stands it stays, whatever is read again behind it.
Future<R?> showReadTask<R>(
  BuildContext context, {
  required TaskSize size,
  required String title,
  required List<ProviderBase<AsyncValue<Object?>>> reads,
  required Widget Function(BuildContext context, WidgetRef ref) builder,
  bool ownFrame = false,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showTask<R>(
    context,
    size: size,
    builder: (_) => UncontrolledProviderScope(
      container: container,
      child: _ReadTask(title: title, reads: reads, builder: builder, ownFrame: ownFrame),
    ),
  );
}

/// What [showReadTask] puts on its surface.
class _ReadTask extends ConsumerStatefulWidget {
  const _ReadTask({required this.title, required this.reads, required this.builder, required this.ownFrame});

  final String title;
  final List<ProviderBase<AsyncValue<Object?>>> reads;
  final Widget Function(BuildContext context, WidgetRef ref) builder;
  final bool ownFrame;

  @override
  ConsumerState<_ReadTask> createState() => _ReadTaskState();
}

class _ReadTaskState extends ConsumerState<_ReadTask> {
  /// Whether every read has answered once: the form then stays, with what the person typed.
  bool _filled = false;

  @override
  Widget build(BuildContext context) {
    final answers = [for (final read in widget.reads) (read: read, value: ref.watch(read))];
    // An answer from before that is being read again is waited out: a form starts from what holds now.
    _filled = _filled || answers.every((a) => a.value.hasValue && !a.value.isLoading && !a.value.hasError);
    final failed = [for (final a in answers) if (a.value.hasError && !a.value.isLoading) a];
    if (_filled && widget.ownFrame) return widget.builder(context, ref);
    return ReadTaskFrame(
      title: widget.title,
      child: _filled
          ? widget.builder(context, ref)
          : failed.isEmpty
          ? const ReadTaskWaiting()
          : ReadFailureBanner(
              error: failed.first.value.error!,
              onRetry: () {
                for (final a in failed) {
                  ref.invalidate(a.read);
                }
              },
            ),
    );
  }
}

/// The surface of a sheet with reads: its [title], and [child] below it, at the same place before and after the answers.
class ReadTaskFrame extends StatelessWidget {
  const ReadTaskFrame({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          child,
        ],
      ),
    ),
  );
}

/// The places of the rows or fields a sheet still reads, each as high as a row of two lines.
class ReadTaskWaiting extends StatelessWidget {
  const ReadTaskWaiting({super.key});

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      key: const ValueKey('read-task-waiting'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 3; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Align(alignment: AlignmentDirectional.centerStart, child: SkeletonLine()),
            subtitle: Align(alignment: AlignmentDirectional.centerStart, child: SkeletonLine(style: small)),
          ),
      ],
    );
  }
}
