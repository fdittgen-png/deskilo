// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The persistent, unobtrusive sign that a task is being recorded, with pause,
// resume and stop in reach on every page. The host places it over its whole
// screen, above its navigator; it takes no tap beside its own controls.
import 'package:deskilo_task_recording/recorder_controller.dart';
import 'package:deskilo_task_recording/task_recording.dart'
    show RecordingEndReason;
import 'package:flutter/material.dart';

import 'recording_ports.dart';
import 'src/guide_sizes.dart';

/// The bar of a live recording, and the notice why one ended by itself;
/// nothing at all while there is neither.
class RecordingBar extends StatefulWidget {
  /// A bar for a recorder in [status].
  const RecordingBar({
    super.key,
    required this.status,
    required this.words,
    required this.commands,
  });

  /// How the recorder is now; null before it said anything.
  final RecorderStatus? status;

  /// What the bar shows and reads out.
  final RecordingWords words;

  /// Does what the person asks of the bar.
  final RecordingCommands commands;

  @override
  State<RecordingBar> createState() => _RecordingBarState();
}

/// Remembers whether the notice of the last recording was put away.
class _RecordingBarState extends State<RecordingBar> {
  bool _noticeClosed = false;

  /// Whether [status] is that of a recording that has not ended.
  static bool _isLive(RecorderStatus? status) =>
      status != null &&
      (status.state == RecorderState.recording ||
          status.state == RecorderState.paused);

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final live = _isLive(status);
    if (live) _noticeClosed = false;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        if (!live &&
            status?.endReason == RecordingEndReason.referenceMissing &&
            !_noticeClosed)
          Positioned(
            left: GuideSizes.gap,
            right: GuideSizes.gap,
            top: top + GuideSizes.gap,
            child: _EndNotice(
              words: widget.words,
              onClose: () => setState(() => _noticeClosed = true),
            ),
          ),
        if (live && status != null)
          PositionedDirectional(
            top: top + GuideSizes.tight,
            end: GuideSizes.gap,
            child: _Pill(
              status: status,
              words: widget.words,
              commands: widget.commands,
            ),
          ),
      ],
    );
  }
}

/// Says that the recording ended because a step was on no known page.
class _EndNotice extends StatelessWidget {
  /// The notice; [onClose] puts it away.
  const _EndNotice({required this.words, required this.onClose});

  final RecordingWords words;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('recording-reference-error'),
    elevation: 6,
    color: Theme.of(context).colorScheme.errorContainer,
    child: Padding(
      padding: const EdgeInsets.all(GuideSizes.gap),
      child: Row(
        children: [
          Expanded(child: Text(words.pageMissing)),
          _PillButton(
            key: const ValueKey('recording-reference-error-close'),
            label: words.close,
            onTap: onClose,
            icon: Icons.close,
          ),
        ],
      ),
    ),
  );
}

/// The sign itself: how the recording goes, and its two buttons.
class _Pill extends StatelessWidget {
  /// The sign for a live recording in [status].
  const _Pill({
    required this.status,
    required this.words,
    required this.commands,
  });

  final RecorderStatus status;
  final RecordingWords words;
  final RecordingCommands commands;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paused = status.state == RecorderState.paused;
    return Semantics(
      container: true,
      liveRegion: true,
      label: paused ? words.paused : words.recordingWith(status.stepCount),
      child: Material(
        key: const ValueKey('recording-indicator'),
        color: scheme.errorContainer,
        shape: const StadiumBorder(),
        elevation: 2,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              key: const ValueKey(
                'recording-indicator-task-recorder-recording',
              ),
              customBorder: const StadiumBorder(),
              onTap: commands.open,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: GuideSizes.inset,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        paused ? Icons.pause_circle : Icons.fiber_manual_record,
                        color: scheme.error,
                        size: 16,
                      ),
                      const SizedBox(width: GuideSizes.tight),
                      ExcludeSemantics(
                        child: Text(
                          paused ? words.paused : words.recording,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Above the navigator there is no Overlay for a Tooltip, so
            // the two controls carry their names as semantics instead.
            _PillButton(
              key: const ValueKey('recording-indicator-pause'),
              label: paused ? words.resume : words.pause,
              icon: paused ? Icons.play_arrow : Icons.pause,
              onTap: paused ? commands.resume : commands.pause,
            ),
            _PillButton(
              key: const ValueKey('recording-indicator-stop'),
              label: words.stop,
              icon: Icons.stop,
              onTap: commands.stop,
            ),
          ],
        ),
      ),
    );
  }
}

/// One round button of the bar, as large as a finger needs it.
class _PillButton extends StatelessWidget {
  /// A button that shows [icon] and is read out as [label].
  const _PillButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      key: const ValueKey('recording-indicator-ink-well'),
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox.square(
        dimension: 48,
        child: Icon(icon, color: Theme.of(context).colorScheme.onErrorContainer),
      ),
    ),
  );
}
