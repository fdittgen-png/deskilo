// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Setting the square of a chosen picture: moved with the mouse, a finger or the arrow keys, closer or further with the
// slider or plus and minus, and seen at once at the sizes and on the grounds where the icon will stand.
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../core/images/emblem_bytes.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/me_kit/business_icon.dart';

/// Asks which square of [picture] is kept; null when the person leaves without one.
Future<SquareSection?> askPictureSection(BuildContext context, ui.Image picture) async {
  final l10n = context.l10n;
  var section = const SquareSection();
  final used = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.pictureSectionTitle,
      submitLabel: l10n.pictureSectionUse,
      submitKey: const ValueKey('picture-section-use'),
      onSubmit: () async => null,
      builder: (context, refresh) => [
        PictureSectionField(
          picture: picture,
          section: section,
          onChange: (change) {
            section = change(section);
            refresh();
          },
        ),
      ],
    ),
  );
  return used ? section : null;
}

/// The square, what moves it, and how the icon looks with it.
class PictureSectionField extends StatelessWidget {
  const PictureSectionField({super.key, required this.picture, required this.section, required this.onChange});

  /// How large the square is set, and how far one key press goes, in shares of it.
  static const double _edge = 240, _step = 0.05, _closer = 0.25;

  /// The sizes an icon stands at: beside a line of text, in a list, at the head of a page.
  static const List<double> _sizes = [24, 40, 96];

  final ui.Image picture;
  final SquareSection section;

  /// Is told what is done to the square, not what it is then: a hand moves it several times before the next frame.
  final void Function(SquareSection Function(SquareSection was) change) onChange;

  void _move(double across, double down) => onChange(
    (was) => was.moved(across, down, width: picture.width.toDouble(), height: picture.height.toDouble()),
  );

  /// What a key does to the square; keys it does not know go on to the page.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || section.whole) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _move(-_step, 0);
      case LogicalKeyboardKey.arrowRight:
        _move(_step, 0);
      case LogicalKeyboardKey.arrowUp:
        _move(0, -_step);
      case LogicalKeyboardKey.arrowDown:
        _move(0, _step);
      case LogicalKeyboardKey.add || LogicalKeyboardKey.equal || LogicalKeyboardKey.numpadAdd:
        onChange((was) => was.zoomed(was.zoom + _closer));
      case LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract:
        onChange((was) => was.zoomed(was.zoom - _closer));
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.pictureSectionHint),
        const SizedBox(height: AppSpacing.md),
        Center(
          child: Focus(
            autofocus: true,
            onKeyEvent: _key,
            child: Builder(
              builder: (context) => Semantics(
                label: l10n.pictureSectionTitle,
                hint: l10n.pictureSectionHint,
                focusable: true,
                // The sheet scrolls under a finger: the square takes the touch at once, so that it moves and not the sheet.
                child: RawGestureDetector(
                  key: const ValueKey('picture-section-square'),
                  gestures: {
                    if (!section.whole)
                      EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                        EagerGestureRecognizer.new,
                        (_) {},
                      ),
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) => Focus.of(context).requestFocus(),
                    onPointerMove: section.whole
                        ? null
                        : (touch) => _move(-touch.localDelta.dx / _edge, -touch.localDelta.dy / _edge),
                    child: _Square(picture, section, _edge, marked: Focus.of(context).hasFocus),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.pictureSectionSize),
        Slider(
          key: const ValueKey('picture-section-size'),
          min: 1,
          max: SquareSection.closest,
          value: section.zoom,
          semanticFormatterCallback: (zoom) => '${(zoom * 100).round()} %',
          onChanged: section.whole ? null : (zoom) => onChange((was) => was.zoomed(zoom)),
        ),
        SwitchListTile(
          key: const ValueKey('picture-section-whole'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.pictureSectionWhole),
          value: section.whole,
          onChanged: (whole) => onChange((was) => was.keeping(whole: whole)),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final (theme, words) in [
          (DeskiloTheme.light(), l10n.coloursLight),
          (DeskiloTheme.dark(), l10n.coloursDark),
        ])
          Theme(
            data: theme,
            child: Material(
              color: theme.colorScheme.surface,
              child: Padding(
                padding: AppSpacing.smAll,
                child: Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final size in _sizes) _Square(picture, section, size),
                    Text(words, style: TextStyle(color: theme.colorScheme.onSurface)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The square of the picture as an icon of [size] shows it; [marked] while the keys move it.
class _Square extends StatelessWidget {
  const _Square(this.picture, this.section, this.size, {this.marked = false});

  final ui.Image picture;
  final SquareSection section;
  final double size;
  final bool marked;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, corners = BusinessIcon.cornersOf(size);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: colours.surface, borderRadius: corners),
      foregroundDecoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: marked ? colours.primary : colours.outline, width: marked ? 3 : 1),
      ),
      child: CustomPaint(painter: _SectionPainter(picture, section)),
    );
  }
}

/// Paints the section of a picture over the square it is given.
class _SectionPainter extends CustomPainter {
  const _SectionPainter(this.picture, this.section);

  final ui.Image picture;
  final SquareSection section;

  @override
  void paint(Canvas canvas, Size size) => drawSection(canvas, picture, section, size.width);

  @override
  bool shouldRepaint(_SectionPainter old) => old.section != section || old.picture != picture;
}
