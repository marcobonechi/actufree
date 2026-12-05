import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A current phone, upright: what a game is laid out for unless a test says
/// otherwise.
const Size kPhoneWindow = Size(402, 874);

/// A tablet on its side, wide enough for a game to put its controls beside
/// the board rather than under it.
const Size kTabletWindow = Size(1112, 834);

/// Plays every test in the file on [window], unless the test sets its own.
///
/// Call it first thing in `main()`.
///
/// Without it, flutter_test hands out an 800x600 window: landscape, and wide
/// enough that a game moves its controls beside the board. Left implicit that
/// turns a whole file of tests about scoring, undo and dialogs into tests
/// about a layout almost nobody is holding, and the layout almost everybody
/// is holding into something only the tests that name a window ever see.
///
/// A test that means another shape still says so and is believed; this only
/// decides what silence means. Pair it with an assertion that silence is
/// still what you think it is — see the layout groups.
void playOn(Size window) {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .implicitView!
      ..physicalSize = window
      ..devicePixelRatio = 1;
  });

  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .implicitView!
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });
}
