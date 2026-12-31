// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A text field with a list of offers beside it, like Flutter's RawAutocomplete and used the same way, but the list never
// changes where the field stands in the words a screen reader gets.
//
// Flutter draws the list of a RawAutocomplete in an OverlayPortal, and the words of such a list never go together with
// those of the page beside it. A page that is alone is counted to what lies around it; the open list makes it a part of
// its own. In a browser every part is an element, and an input in an element that moves loses the cursor. Here the list
// is an entry of the overlay whose words are a part of their own from the start, so that the page stays as it is.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// The text field [fieldViewBuilder] with the offers of [optionsBuilder] beside it, where there is more room.
class OfferAutocomplete<T extends Object> extends StatefulWidget {
  const OfferAutocomplete({
    super.key,
    required this.textEditingController,
    required this.focusNode,
    required this.optionsBuilder,
    required this.displayStringForOption,
    required this.fieldViewBuilder,
    required this.optionsViewBuilder,
    this.onSelected,
    this.optionsViewOpenDirection = OptionsViewOpenDirection.down,
  });

  final TextEditingController textEditingController;
  final FocusNode focusNode;

  /// The offers for what the field holds.
  final AutocompleteOptionsBuilder<T> optionsBuilder;

  /// What the field shows of an offer that was taken.
  final AutocompleteOptionToString<T> displayStringForOption;
  final AutocompleteFieldViewBuilder fieldViewBuilder;

  /// The open list; the marked offer is told by [AutocompleteHighlightedOption].
  final AutocompleteOptionsViewBuilder<T> optionsViewBuilder;
  final AutocompleteOnSelected<T>? onSelected;
  final OptionsViewOpenDirection optionsViewOpenDirection;

  @override
  State<OfferAutocomplete<T>> createState() => _OfferAutocompleteState<T>();
}

class _OfferAutocompleteState<T extends Object> extends State<OfferAutocomplete<T>> {
  /// How many offers a page key goes on.
  static const _pageSize = 4;

  /// The list while it is open.
  OverlayEntry? _list;

  /// Where the list was drawn last beside the field, to see when the field has moved.
  _Place? _drawnAt;

  Iterable<T> _options = const [];

  /// The offer taken last, until the text is changed.
  T? _selection;
  String? _lastText;

  /// Counts the changes of the text: the answer to an older one is not shown.
  var _asked = 0;

  /// True while an offer is written into the field: that is no new search.
  bool _selecting = false;
  final _marked = ValueNotifier<int>(0);

  bool get _canShow => widget.focusNode.hasFocus && _options.isNotEmpty;

  late final Map<Type, Action<Intent>> _actions = {
    AutocompletePreviousOptionIntent: _markAction<AutocompletePreviousOptionIntent>(() => _marked.value - 1),
    AutocompleteNextOptionIntent: _markAction<AutocompleteNextOptionIntent>(() => _marked.value + 1),
    AutocompleteFirstOptionIntent: _markAction<AutocompleteFirstOptionIntent>(() => 0),
    AutocompleteLastOptionIntent: _markAction<AutocompleteLastOptionIntent>(() => _options.length - 1),
    AutocompletePreviousPageOptionIntent: _markAction<AutocompletePreviousPageOptionIntent>(() => _marked.value - _pageSize),
    AutocompleteNextPageOptionIntent: _markAction<AutocompleteNextPageOptionIntent>(() => _marked.value + _pageSize),
    DismissIntent: CallbackAction<DismissIntent>(onInvoke: _dismiss),
  };

  /// The keys that move the mark.
  static Map<ShortcutActivator, Intent> get _shortcuts {
    final apple = defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;
    return {
      const SingleActivator(LogicalKeyboardKey.arrowUp): const AutocompletePreviousOptionIntent(),
      const SingleActivator(LogicalKeyboardKey.arrowDown): const AutocompleteNextOptionIntent(),
      const SingleActivator(LogicalKeyboardKey.pageUp): const AutocompletePreviousPageOptionIntent(),
      const SingleActivator(LogicalKeyboardKey.pageDown): const AutocompleteNextPageOptionIntent(),
      SingleActivator(LogicalKeyboardKey.arrowUp, meta: apple, control: !apple): const AutocompleteFirstOptionIntent(),
      SingleActivator(LogicalKeyboardKey.arrowDown, meta: apple, control: !apple): const AutocompleteLastOptionIntent(),
    };
  }

  /// Marks the offer at [place], opening the list first when it was closed.
  Action<I> _markAction<I extends Intent>(int Function() place) => _WhileOffered<I>(
    offered: () => _canShow,
    onInvoke: (_) {
      _showOrClose();
      _mark(place());
      return null;
    },
  );

  /// Marks the offer at [place], or the nearest there is.
  void _mark(int place) => _marked.value = _options.isEmpty ? 0 : place.clamp(0, _options.length - 1);

  /// Closes the open list; with none open the key belongs to what lies around the field.
  Object? _dismiss(DismissIntent intent) {
    if (_list == null) return Actions.maybeInvoke(context, intent);
    _close();
    return null;
  }

  @override
  void initState() {
    super.initState();
    widget.textEditingController.addListener(_textChanged);
    widget.focusNode.addListener(_showOrClose);
  }

  @override
  void didUpdateWidget(OfferAutocomplete<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.textEditingController != widget.textEditingController) {
      oldWidget.textEditingController.removeListener(_textChanged);
      widget.textEditingController.addListener(_textChanged);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_showOrClose);
      widget.focusNode.addListener(_showOrClose);
    }
    // the list is drawn by the overlay, which may not be built anew from here
    if (_list != null) SchedulerBinding.instance.addPostFrameCallback((_) => _list?.markNeedsBuild());
  }

  @override
  void dispose() {
    widget.textEditingController.removeListener(_textChanged);
    widget.focusNode.removeListener(_showOrClose);
    _close();
    _marked.dispose();
    super.dispose();
  }

  /// Asks for the offers of a new text and shows them.
  Future<void> _textChanged() async {
    final value = widget.textEditingController.value;
    if (_selecting || value.text == _lastText) return;
    _lastText = value.text;
    final asked = ++_asked;
    final options = await widget.optionsBuilder(value);
    if (!mounted || asked != _asked) return;
    if (_options.isEmpty != options.isEmpty) _announce(found: options.isNotEmpty);
    _options = options;
    _mark(_marked.value);
    final selection = _selection;
    if (selection != null && value.text != widget.displayStringForOption(selection)) _selection = null;
    _showOrClose();
    _list?.markNeedsBuild();
  }

  /// Tells a screen reader whether there are offers, where the system takes such words.
  void _announce({required bool found}) {
    if (!MediaQuery.supportsAnnounceOf(context)) return;
    final words = WidgetsLocalizations.of(context);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        found ? words.searchResultsFound : words.noResultsFound,
        words.textDirection,
      ),
    );
  }

  /// Opens the list while the field has the focus and there are offers, and closes it otherwise.
  void _showOrClose() {
    if (!_canShow) return _close();
    if (_list != null) return;
    final overlay = Overlay.of(context);
    final themes = InheritedTheme.capture(from: context, to: overlay.context);
    final list = _list = OverlayEntry(
      builder: (_) => themes.wrap(Directionality(textDirection: Directionality.of(context), child: _offers(overlay))),
    );
    // Right above its page: what is opened over the page, a question say, lies over the list too.
    final route = ModalRoute.of(context);
    final page = route?.navigator?.overlay == overlay ? route?.overlayEntries.lastOrNull : null;
    overlay.insert(list, above: page);
    _followField(list);
  }

  /// Closes the list, if it is open.
  void _close() {
    _list
      ?..remove()
      ..dispose();
    _list = null;
    _drawnAt = null;
  }

  /// Draws [list] anew after every frame that moved the field: the page was scrolled, or a keyboard came up.
  void _followField(OverlayEntry list) => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _list != list) return;
    if (_drawnAt != _placeIn(Overlay.of(context))) list.markNeedsBuild();
    _followField(list);
  });

  /// Where the field stands in [overlay], and how much of [overlay] is free; null while the field is not laid out.
  _Place? _placeIn(OverlayState overlay) {
    final field = context.findRenderObject();
    final area = overlay.context.findRenderObject();
    if (field is! RenderBox || area is! RenderBox || !field.hasSize || !area.hasSize) return null;
    final media = MediaQuery.of(overlay.context);
    return (
      field: MatrixUtils.transformRect(field.getTransformTo(area), Offset.zero & field.size),
      free: media.padding.deflateRect(media.viewInsets.deflateRect(Offset.zero & area.size)),
    );
  }

  /// The list, as wide as the field and not higher than the room on its side of the field.
  Widget _offers(OverlayState overlay) {
    final place = _drawnAt = _placeIn(overlay);
    if (place == null) return const SizedBox.shrink();
    final (:field, :free) = place;
    final above = field.top - free.top;
    final below = free.bottom - field.bottom;
    final up = switch (widget.optionsViewOpenDirection) {
      OptionsViewOpenDirection.up => true,
      OptionsViewOpenDirection.down => false,
      OptionsViewOpenDirection.mostSpace => above > below,
    };
    final height = math.max(up ? above : below, kMinInteractiveDimension);
    return Stack(
      children: [
        Positioned(
          left: field.left,
          top: up ? field.top - height : field.bottom,
          width: field.width,
          height: height,
          child: Align(
            alignment: up ? AlignmentDirectional.bottomStart : AlignmentDirectional.topStart,
            child: TextFieldTapRegion(
              child: AutocompleteHighlightedOption(
                highlightIndexNotifier: _marked,
                child: ExcludeFocus(
                  // a part of its own, read right after the field
                  child: Semantics(
                    container: true,
                    traversalChildIdentifier: this,
                    child: Builder(builder: (context) => widget.optionsViewBuilder(context, _take, _options)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Takes [option] into the field and closes the list.
  void _take(T option) {
    if (option == _selection) return;
    _selecting = true;
    _selection = option;
    final text = _lastText = widget.displayStringForOption(option);
    widget.textEditingController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    widget.onSelected?.call(option);
    _close();
    _selecting = false;
  }

  /// Takes the marked offer of the open list.
  void _takeMarked() {
    if (_list != null) _take(_options.elementAt(_marked.value));
  }

  @override
  Widget build(BuildContext context) => Semantics(
    traversalParentIdentifier: this,
    child: TextFieldTapRegion(
      child: Shortcuts(
        shortcuts: _shortcuts,
        child: Actions(
          actions: _actions,
          child: Builder(
            builder: (context) =>
                widget.fieldViewBuilder(context, widget.textEditingController, widget.focusNode, _takeMarked),
          ),
        ),
      ),
    ),
  );
}

/// The place of a field in its overlay, and the part of the overlay that neither the keyboard nor the system covers.
typedef _Place = ({Rect field, Rect free});

/// An action that takes its key only while there are offers; else the key goes on to the text field.
class _WhileOffered<I extends Intent> extends CallbackAction<I> {
  _WhileOffered({required this.offered, required super.onInvoke});

  final bool Function() offered;

  @override
  bool isEnabled(covariant I intent) => offered();

  @override
  bool consumesKey(covariant I intent) => isEnabled(intent);
}
