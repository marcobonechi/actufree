import 'package:chess_engine/chess_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_kit/puzzle_kit.dart';
import 'package:puzzles_app/chess/board_view.dart';
import 'package:puzzles_app/chess/bot_runner.dart';
import 'package:puzzles_app/chess/chess_screen.dart';
import 'package:puzzles_app/theme.dart';

import 'chess_match_test.dart' show HeldMove, firstLegalMove;

/// A current phone, upright: what the board is laid out for unless a test
/// says otherwise.
const Size kPhoneWindow = Size(402, 874);

void main() {
  // The window flutter_test hands out by default is 800x600 — landscape, and
  // wide enough that the board puts its players in a side panel. Left
  // implicit, that quietly made this whole file a tablet test, promotion and
  // checkmate and all, none of which are about layout and all of which happen
  // mostly on a phone. The panel is worth testing; it is worth testing on
  // purpose, which the layout group below does.
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .implicitView!
      ..physicalSize = kPhoneWindow
      ..devicePixelRatio = 1;
  });

  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .implicitView!
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  Widget host(
    ChessGame game, {
    GameStore? store,
    Opponent opponent = const Opponent.twoPlayers(),
    MoveChooser chooser = firstLegalMove,
    bool facing = false,
  }) =>
      MaterialApp(
        theme: actufreeTheme(Brightness.light),
        home: ChessScreen(
          initial: game,
          store: store,
          opponent: opponent,
          chooser: chooser,
          facing: facing,
        ),
      );

  ChessGame gameOn(String fen) =>
      ChessGame.fromPosition(Position.fromFen(fen));

  /// Taps the square named [name], allowing for the board being turned round.
  Future<void> tapSquare(
    WidgetTester tester,
    String name, {
    bool flipped = false,
  }) async {
    final board = tester.getRect(find.byType(ChessBoardView));
    final cell = board.width / boardSize;
    final square = Square.parse(name);
    final row = flipped ? boardSize - 1 - square.row : square.row;
    final col = flipped ? boardSize - 1 - square.col : square.col;
    await tester.tapAt(
      board.topLeft + Offset((col + 0.5) * cell, (row + 0.5) * cell),
    );
    await tester.pumpAndSettle();
  }

  /// Plays a line given as pairs of squares.
  Future<void> playLine(WidgetTester tester, List<String> squares) async {
    for (final square in squares) {
      await tapSquare(tester, square);
    }
  }

  String statusOf(WidgetTester tester, PieceColor color) =>
      tester.widget<Text>(find.byKey(ValueKey<String>('status-${color.name}')))
          .data!;

  testWidgets('shows a board and a bar for each player', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));

    expect(find.byType(ChessBoardView), findsOneWidget);
    expect(find.text('White'), findsOneWidget);
    expect(find.text('Black'), findsOneWidget);
    expect(statusOf(tester, PieceColor.white), 'To move');
    expect(statusOf(tester, PieceColor.black), 'Waiting');
  });

  testWidgets('a tap on a piece and a tap on a square plays the move', (
    tester,
  ) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    await playLine(tester, <String>['e2', 'e4']);

    expect(statusOf(tester, PieceColor.white), 'Waiting');
    expect(statusOf(tester, PieceColor.black), 'To move');
  });

  testWidgets('a tap on an illegal square leaves the board alone', (
    tester,
  ) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    await playLine(tester, <String>['e2', 'e5']);

    expect(statusOf(tester, PieceColor.white), 'To move');
  });

  testWidgets('says when a king is in check', (tester) async {
    await tester.pumpWidget(host(gameOn('4k3/8/8/8/8/8/8/R3K3 w - - 0 1')));
    await playLine(tester, <String>['a1', 'a8']);

    expect(statusOf(tester, PieceColor.black), 'In check');
  });

  testWidgets('asks what a pawn becomes, and promotes to it', (tester) async {
    // The black rook is there so the game does not end in a draw the moment
    // a lone knight appears on the board.
    await tester.pumpWidget(host(gameOn('4k3/1P6/8/8/8/8/7r/4K3 w - - 0 1')));
    await playLine(tester, <String>['b7', 'b8']);

    expect(find.byKey(const ValueKey<String>('promotion')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('promote-knight')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('promotion')), findsNothing);
    expect(statusOf(tester, PieceColor.black), 'To move');
  });

  testWidgets('announces a checkmate and offers another game', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    // The fool's mate: 1. f3 e5 2. g4 Qh4#.
    await playLine(
      tester,
      <String>['f2', 'f3', 'e7', 'e5', 'g2', 'g4', 'd8', 'h4'],
    );

    expect(find.byKey(const ValueKey<String>('game-over')), findsOneWidget);
    expect(find.text('Checkmate'), findsOneWidget);
    expect(find.text('Black wins.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('play-again')));
    await tester.pumpAndSettle();
    expect(statusOf(tester, PieceColor.white), 'To move');
    expect(find.byKey(const ValueKey<String>('game-over')), findsNothing);
  });

  testWidgets('lets a mated player take the move back', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    await playLine(
      tester,
      <String>['f2', 'f3', 'e7', 'e5', 'g2', 'g4', 'd8', 'h4'],
    );
    await tester.tap(find.byKey(const ValueKey<String>('take-back')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('game-over')), findsNothing);
    expect(statusOf(tester, PieceColor.black), 'To move');
  });

  testWidgets('takes the last move back', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    await playLine(tester, <String>['e2', 'e4']);
    await tester.tap(find.byKey(const ValueKey<String>('undo')));
    await tester.pumpAndSettle();

    expect(statusOf(tester, PieceColor.white), 'To move');
  });

  testWidgets('turns the board around, players and all', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    final whiteFirst =
        tester.getCenter(find.byKey(const ValueKey<String>('player-white')));
    final blackFirst =
        tester.getCenter(find.byKey(const ValueKey<String>('player-black')));
    expect(whiteFirst.dy, greaterThan(blackFirst.dy),
        reason: 'White starts at the bottom');

    await tester.tap(find.byKey(const ValueKey<String>('flip')));
    await tester.pumpAndSettle();

    expect(
      tester.getCenter(find.byKey(const ValueKey<String>('player-white'))).dy,
      lessThan(
        tester.getCenter(find.byKey(const ValueKey<String>('player-black'))).dy,
      ),
    );

    // And the squares have moved with it: e2 is now where e7 was.
    await tapSquare(tester, 'e7', flipped: true);
    await tapSquare(tester, 'e5', flipped: true);
    expect(statusOf(tester, PieceColor.white), 'To move',
        reason: 'Black moved, so it is White again');
  });

  group('facing each other', () {
    Finder barFor(PieceColor color) => find.ancestor(
          of: find.byKey(ValueKey<String>('player-${color.name}')),
          matching: find.byType(RotatedBox),
        );

    // Once per layout, with the window said out loud. The default test window
    // is landscape and wide enough for the side panel, so a facing test that
    // left the size alone would check the panel twice over and the stack —
    // which is what a phone shows, and what two people round a phone are
    // using — not at all. Each case then asserts which layout it got, so the
    // pair cannot quietly collapse into one again.
    for (final (String where, Size window, bool beside) in <(String, Size, bool)>[
      ('stacked on a phone', kPhoneWindow, false),
      ('beside the board on a tablet', Size(1112, 834), true),
    ]) {
      testWidgets('turns the far side around, $where', (tester) async {
        tester.view.physicalSize = window;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(host(ChessGame.newGame()));
        await tester.pumpAndSettle();
        expect(barFor(PieceColor.black), findsNothing);

        await tester.tap(find.byKey(const ValueKey<String>('facing')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final board = tester.getRect(find.byType(ChessBoardView));
        final black =
            tester.getRect(find.byKey(const ValueKey<String>('player-black')));
        expect(black.left > board.right, beside,
            reason: 'this window was meant to lay out $where');

        expect(barFor(PieceColor.black), findsOneWidget,
            reason: 'Black is at the far end, reading from the other side');
        expect(barFor(PieceColor.white), findsNothing);

        // The board itself has not moved: e2 is still e2.
        await tapSquare(tester, 'e2');
        await tapSquare(tester, 'e4');
        expect(statusOf(tester, PieceColor.black), 'To move');

        // Turning the board round takes the upside-down side with it.
        await tester.tap(find.byKey(const ValueKey<String>('flip')));
        await tester.pumpAndSettle();
        expect(barFor(PieceColor.white), findsOneWidget);
        expect(barFor(PieceColor.black), findsNothing);
      });
    }
  });

  testWidgets('counts the material one side is up', (tester) async {
    await tester.pumpWidget(host(ChessGame.newGame()));
    await playLine(
      tester,
      <String>['e2', 'e4', 'd7', 'd5', 'e4', 'd5'],
    );

    expect(find.byKey(const ValueKey<String>('lead-white')), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('lead-black')), findsNothing);
  });

  /// Plays [plies] moves, taking something whenever there is something to
  /// take.
  ///
  /// A pile of captured men is the one thing the side panel has less room for
  /// than the board does — 300 points against a board that may be 720 — and
  /// hand-writing a line long enough to fill it would be a line nobody could
  /// check. This asks the engine for one instead.
  ChessGame capturesGalore(int plies) {
    var game = ChessGame.newGame();
    for (var i = 0; i < plies && !game.isOver; i++) {
      final moves = game.position.legalMoves;
      game = game.play(
        moves.firstWhere((Move move) => move.isCapture, orElse: () => moves.first),
      );
    }
    return game;
  }

  testWidgets('piles the taken men into the side panel without bursting it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1112, 834);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = capturesGalore(60);
    expect(game.capturedBy(PieceColor.white).length, greaterThan(6),
        reason: 'a thin row would not be testing anything');

    await tester.pumpWidget(host(game));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey<String>('player-white')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('player-black')), findsOneWidget);
  });

  group('layout', () {
    testWidgets('a test that says nothing is playing on a phone', (
      tester,
    ) async {
      // The guard on the setUp above. Everything in this file that does not
      // ask for a window is making claims about the stacked layout, and would
      // go on passing while saying something about the panel instead if this
      // ever drifted back.
      await tester.pumpWidget(host(ChessGame.newGame()));
      await tester.pumpAndSettle();

      final board = tester.getRect(find.byType(ChessBoardView));
      final black =
          tester.getRect(find.byKey(const ValueKey<String>('player-black')));
      expect(black.bottom, lessThanOrEqualTo(board.top),
          reason: 'the players are above and below, not beside');
    });

    Future<void> openOn(WidgetTester tester, Size window) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(ChessGame.newGame()));
      await tester.pumpAndSettle();
    }

    for (final size in <Size>[
      Size(320, 568), // the smallest phone still worth supporting
      Size(402, 874), // a current phone
      Size(874, 402), // the same phone on its side
      Size(834, 1112), // a tablet
      Size(1112, 834), // the same tablet on its side
      Size(507, 1112), // the tablet sharing its screen with another app
    ]) {
      testWidgets('fits ${size.width.toInt()}x${size.height.toInt()}', (
        tester,
      ) async {
        await openOn(tester, size);

        // An overflow is reported as an exception rather than a failure, so
        // the board being on screen is not on its own enough to pass.
        expect(tester.takeException(), isNull);
        final board = tester.getRect(find.byType(ChessBoardView));
        expect(board.width, closeTo(board.height, 0.01), reason: 'not square');
        expect(board.width, greaterThan(120));
        expect(find.byKey(const ValueKey<String>('player-white')),
            findsOneWidget);
        expect(find.byKey(const ValueKey<String>('player-black')),
            findsOneWidget);
      });
    }

    testWidgets('stacks the players above and below on an upright window', (
      tester,
    ) async {
      await openOn(tester, const Size(834, 1112));

      final board = tester.getRect(find.byType(ChessBoardView));
      final white = tester.getRect(
        find.byKey(const ValueKey<String>('player-white')),
      );
      final black = tester.getRect(
        find.byKey(const ValueKey<String>('player-black')),
      );
      expect(black.bottom, lessThanOrEqualTo(board.top), reason: 'above');
      expect(white.top, greaterThanOrEqualTo(board.bottom), reason: 'below');
    });

    testWidgets('moves the players into a column beside the board', (
      tester,
    ) async {
      await openOn(tester, const Size(1112, 834));

      final board = tester.getRect(find.byType(ChessBoardView));
      final white = tester.getRect(
        find.byKey(const ValueKey<String>('player-white')),
      );
      final black = tester.getRect(
        find.byKey(const ValueKey<String>('player-black')),
      );
      expect(white.left, greaterThanOrEqualTo(board.right));
      expect(black.left, greaterThanOrEqualTo(board.right));
      // Each still at their own end of the board, the way the stack has them.
      expect(black.top, lessThan(white.top));
      // And the point of the move: the board gets the height the two bars
      // used to cost it, instead of the width that was going spare.
      expect(board.width, greaterThan(560));
    });

    testWidgets('a tablet gets a bigger board than the old cap allowed', (
      tester,
    ) async {
      // The board was capped at 560 whatever the screen was.
      await openOn(tester, const Size(834, 1112));
      expect(tester.getSize(find.byType(ChessBoardView)).width,
          greaterThan(560));
    });
  });

  group('with a store', () {
    testWidgets('keeps the game as it is played, and drops it when it ends', (
      tester,
    ) async {
      final store = GameStore(MemoryStore());
      await tester.pumpWidget(host(ChessGame.newGame(), store: store));

      await playLine(tester, <String>['f2', 'f3', 'e7', 'e5']);
      final saved =
          await store.load('chess', ChessSave.fromJson, slot: kChessSlot);
      expect(saved, isNotNull);
      expect(saved!.game.notation, <String>['f3', 'e5']);
      expect(saved.opponent, const Opponent.twoPlayers());

      await playLine(tester, <String>['g2', 'g4', 'd8', 'h4']);
      expect(await store.has('chess', slot: kChessSlot), isFalse,
          reason: 'a finished game is not something to resume into');
    });

    testWidgets('remembers which way the two of them were sitting', (
      tester,
    ) async {
      final store = GameStore(MemoryStore());
      await tester.pumpWidget(host(ChessGame.newGame(), store: store));
      await playLine(tester, <String>['e2', 'e4']);
      expect(
        (await store.load('chess', ChessSave.fromJson, slot: kChessSlot))!
            .facing,
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey<String>('facing')));
      await tester.pumpAndSettle();
      final saved =
          await store.load('chess', ChessSave.fromJson, slot: kChessSlot);
      expect(saved!.facing, isTrue,
          reason: 'the button alone is worth writing the save for');

      // And a game opened back up that way starts turned round.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(saved.game, store: store, facing: true));
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey<String>('player-black')),
          matching: find.byType(RotatedBox),
        ),
        findsOneWidget,
      );
    });

    testWidgets('picks a resumed game up where it was left', (tester) async {
      final store = GameStore(MemoryStore());
      final part = ChessGame.newGame().playFrom(
        Square.parse('e2'),
        Square.parse('e4'),
      )!;
      await store.save(ChessSave(game: part), slot: kChessSlot);
      await tester.pumpWidget(host(part, store: store));

      expect(statusOf(tester, PieceColor.black), 'To move');
      await playLine(tester, <String>['e7', 'e5']);
      expect(statusOf(tester, PieceColor.white), 'To move');
    });

    testWidgets('shows the dialog again for a game that ended off screen', (
      tester,
    ) async {
      // Shutting the app on the mating move rather than tapping through the
      // dialog should not leave the players wondering.
      await tester.pumpWidget(
        host(
          gameOn('rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('game-over')), findsOneWidget);
    });
  });

  group('against the computer', () {
    const opponent = Opponent.computer(
      level: BotLevel.easy,
      plays: PieceColor.black,
    );

    testWidgets('says it is thinking, then plays', (tester) async {
      final held = HeldMove();
      await tester.pumpWidget(
        host(ChessGame.newGame(), opponent: opponent, chooser: held.choose),
      );
      await playLine(tester, <String>['e2', 'e4']);

      expect(statusOf(tester, PieceColor.black), 'Thinking…');
      held.answer();
      await tester.pumpAndSettle();
      expect(statusOf(tester, PieceColor.black), 'Easy');
      expect(statusOf(tester, PieceColor.white), 'To move');
    });

    testWidgets('offers nobody a seat opposite', (tester) async {
      await tester.pumpWidget(host(ChessGame.newGame(), opponent: opponent));

      expect(find.byKey(const ValueKey<String>('facing')), findsNothing);
    });

    testWidgets('undo takes back your move and its reply', (tester) async {
      await tester.pumpWidget(host(ChessGame.newGame(), opponent: opponent));
      await playLine(tester, <String>['e2', 'e4']);
      await tester.tap(find.byKey(const ValueKey<String>('undo')));
      await tester.pumpAndSettle();

      expect(statusOf(tester, PieceColor.white), 'To move');
      // Back to the starting position, so e2 is a pawn to be picked up again.
      await playLine(tester, <String>['e2', 'e4']);
      expect(statusOf(tester, PieceColor.white), 'To move');
    });

    testWidgets('keeps the opponent in the save', (tester) async {
      final store = GameStore(MemoryStore());
      await tester.pumpWidget(
        host(ChessGame.newGame(), store: store, opponent: opponent),
      );
      await playLine(tester, <String>['e2', 'e4']);

      final saved =
          await store.load('chess', ChessSave.fromJson, slot: kChessSlot);
      expect(saved!.opponent, opponent);
    });
  });
}
