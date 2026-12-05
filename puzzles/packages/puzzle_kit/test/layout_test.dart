import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_kit/puzzle_kit.dart';

void main() {
  PlaySpace spaceOf(double width, double height) =>
      PlaySpace.from(BoxConstraints.tightFor(width: width, height: height));

  group('PlaySpace', () {
    test('reads the window it is given, not the device it is on', () {
      // The same app, the same iPad, two different answers — which is the
      // point. The second is the app in Split View.
      expect(spaceOf(1194, 834).hasRoomBeside, isTrue);
      expect(spaceOf(507, 834).hasRoomBeside, isFalse);
    });

    test('puts the controls beside the board only when width is spare', () {
      expect(spaceOf(874, 402).hasRoomBeside, isTrue, reason: 'phone on side');
      expect(spaceOf(402, 874).hasRoomBeside, isFalse, reason: 'phone upright');
      expect(spaceOf(834, 1210).hasRoomBeside, isFalse, reason: 'iPad upright');
      expect(spaceOf(1210, 834).hasRoomBeside, isTrue, reason: 'iPad on side');
    });

    test('keeps the stack on a window too narrow to give width away', () {
      // Landscape, but a Slide Over panel's worth of width: there is nothing
      // to spare, so the tray stays under the board.
      expect(spaceOf(560, 400).hasRoomBeside, isFalse);
      expect(spaceOf(600, 400).hasRoomBeside, isTrue);
    });

    test('a square window counts as upright', () {
      // Nothing is spare when the two are equal, and the stack is the layout
      // that fits anywhere.
      expect(spaceOf(800, 800).hasRoomBeside, isFalse);
    });

    test('unbounded constraints fall back to the narrowest layout', () {
      final space = PlaySpace.from(const BoxConstraints());
      expect(space.isCompact, isTrue);
      expect(space.hasRoomBeside, isFalse);
    });

    test('a reading column widens on a big screen but does not fill it', () {
      expect(spaceOf(402, 874).readingWidth, 460);
      // An 11-inch iPad upright, which Material's 840 boundary would have
      // called a phone.
      expect(spaceOf(834, 1210).readingWidth, 600);
      // Well short of the window either way: the cap is the point.
      expect(spaceOf(1366, 1024).readingWidth, lessThan(1366 / 2));
    });

    test('isCompact is about a phone-sized window', () {
      expect(spaceOf(402, 874).isCompact, isTrue);
      expect(spaceOf(599, 874).isCompact, isTrue);
      expect(spaceOf(600, 874).isCompact, isFalse);
    });
  });

  group('ReadingColumn', () {
    Future<double> widthOn(WidgetTester tester, Size window) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: ReadingColumn(
            child: SizedBox.expand(child: Placeholder()),
          ),
        ),
      );
      return tester.getSize(find.byType(Placeholder)).width;
    }

    testWidgets('does not stretch across a tablet', (tester) async {
      expect(await widthOn(tester, const Size(1024, 1366)), 600);
      expect(await widthOn(tester, const Size(1366, 1024)), 600);
    });

    testWidgets('gives a phone everything it has', (tester) async {
      // The cap is a ceiling rather than a width, so a window narrower than
      // it keeps the full width instead of being squeezed to 460.
      expect(await widthOn(tester, const Size(402, 874)), 402);
      expect(await widthOn(tester, const Size(320, 568)), 320);
    });
  });
}
