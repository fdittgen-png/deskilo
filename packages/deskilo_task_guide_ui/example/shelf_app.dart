// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shelf on the screen: its two pages, and the layers of the packages over
// them.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';

import 'shelf.dart';
import 'shelf_catalogue.dart';
import 'shelf_words.dart';

/// The app: a Navigator with two pages, watched by two observers.
class ShelfApp extends StatelessWidget {
  /// The app that shows [shelf].
  const ShelfApp({super.key, required this.shelf});

  /// The books, the recorder and the guide.
  final Shelf shelf;

  @override
  Widget build(BuildContext context) => MaterialApp(
    scaffoldMessengerKey: shelf.messenger,
    navigatorObservers: [
      shelf.navigator,
      WindowObserver(shelf.capture.windowChanged),
    ],
    builder: (_, child) => ShelfLayers(shelf: shelf, child: child!),
    routes: {
      shelfPage: (_) => ShelfListPage(shelf: shelf),
      bookPage: (_) => BookFormPage(shelf: shelf),
    },
  );
}

/// Puts the capture around the app, and the bar and the guide over it.
class ShelfLayers extends StatefulWidget {
  /// The layers of [shelf] over the Navigator in [child].
  const ShelfLayers({super.key, required this.shelf, required this.child});

  /// The books, the recorder and the guide.
  final Shelf shelf;

  /// The pages.
  final Widget child;

  @override
  State<ShelfLayers> createState() => _ShelfLayersState();
}

/// Listens for as long as the layers are on the screen.
class _ShelfLayersState extends State<ShelfLayers> {
  late final ControlCapture _capture = widget.shelf.capture;

  @override
  void initState() {
    super.initState();
    _capture.attach();
  }

  @override
  void dispose() {
    _capture.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shelf = widget.shelf;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _capture.onPointerDown,
      onPointerUp: _capture.onPointerUp,
      onPointerCancel: _capture.onPointerCancel,
      child: Stack(
        children: [
          Actions(
            dispatcher: _capture.guideListener.dispatcher,
            actions: const <Type, Action<Intent>>{},
            child: widget.child,
          ),
          Positioned.fill(
            child: StreamBuilder(
              stream: shelf.recorder.changes,
              builder: (_, status) => RecordingBar(
                status: status.data,
                words: const ShelfRecordingWords(),
                commands: shelf,
              ),
            ),
          ),
          Positioned.fill(
            child: GuideHost(
              session: shelf.session.state,
              commands: shelf.session,
              navigator: shelf.navigator,
              pages: const ShelfPages(),
              names: shelfNames,
              words: (_) => const ShelfGuideWords(),
              blocked: false,
              motion: !MediaQuery.disableAnimationsOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// The list of the books, with the button to add one.
class ShelfListPage extends StatelessWidget {
  /// The list of [shelf].
  const ShelfListPage({super.key, required this.shelf});

  /// The books, the recorder and the guide.
  final Shelf shelf;

  /// Asks what the recording may keep, then starts it. A person who closes
  /// the question records nothing.
  Future<void> _record(BuildContext context) async {
    final values = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text(ShelfText.recordQuestion),
        actions: [
          TextButton(
            key: const ValueKey('recording-without-values'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text(ShelfText.withoutValues),
          ),
          TextButton(
            key: const ValueKey('recording-with-values'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(ShelfText.withValues),
          ),
        ],
      ),
    );
    if (values != null) await shelf.record(values: values);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(ShelfText.byKey['page.shelf']!)),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          key: const ValueKey('book-add'),
          onPressed: () => Navigator.pushNamed(context, bookPage),
          child: Text(ShelfText.byKey['book-add']!),
        ),
        TextButton(
          key: const ValueKey('recording-start'),
          onPressed: () => _record(context),
          child: const Text(ShelfText.record),
        ),
        ValueListenableBuilder(
          valueListenable: shelf.session.offered,
          builder: (_, guide, _) => TextButton(
            key: const ValueKey('guide-start'),
            onPressed: guide == null ? null : () => shelf.session.follow(guide),
            child: const Text(ShelfText.follow),
          ),
        ),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: shelf.books,
            builder: (_, books, _) => ListView(
              children: [
                for (final book in books)
                  ListTile(
                    title: Text(book.title),
                    subtitle: book.lent
                        ? Text(ShelfText.byKey['book-lent']!)
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// The form of a new book.
class BookFormPage extends StatefulWidget {
  /// A form that saves on [shelf].
  const BookFormPage({super.key, required this.shelf});

  /// The books, the recorder and the guide.
  final Shelf shelf;

  @override
  State<BookFormPage> createState() => _BookFormPageState();
}

/// Holds what is entered until it is saved.
class _BookFormPageState extends State<BookFormPage> {
  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  bool _lent = false;
  bool _refused = false;

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  /// Saves the book and goes back to the list, or says what is missing.
  Future<void> _save() async {
    // On a touch screen the field keeps the focus while the button is pressed.
    // It is left first, so that a recording has the text before the command.
    if (_titleFocus.hasFocus) {
      _titleFocus.unfocus();
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    final book = Book(_title.text.trim(), lent: _lent);
    final kept = await widget.shelf.save(book);
    if (!mounted) return;
    if (kept) {
      Navigator.pop(context);
      return;
    }
    setState(() => _refused = true);
    _titleFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(ShelfText.byKey['page.book']!)),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const ValueKey('book-title'),
          controller: _title,
          focusNode: _titleFocus,
          decoration: InputDecoration(
            labelText: ShelfText.byKey['book-title'],
            errorText: _refused ? ShelfText.titleMissing : null,
          ),
        ),
        SwitchListTile(
          key: const ValueKey('book-lent'),
          title: Text(ShelfText.byKey['book-lent']!),
          value: _lent,
          onChanged: (lent) => setState(() => _lent = lent),
        ),
        TextButton(
          key: const ValueKey('book-save'),
          onPressed: _save,
          child: Text(ShelfText.byKey['book-save']!),
        ),
      ],
    ),
  );
}
