import 'dart:async';
import 'dart:math';

import 'package:blockblast_engine/blockblast_engine.dart';
import 'package:flutter/material.dart';
import 'package:puzzle_kit/puzzle_kit.dart';

import '../theme.dart';
import 'block_game.dart';
import 'board_view.dart';
import 'hand_tray.dart';

/// The slot a game in progress is kept in.
///
/// One slot, unlike Sudoku's slot per difficulty: there is only ever one Block
/// Blast run, and starting another is what ends the last one.
const String kBlockSlot = 'current';

/// Opens Block Blast, resuming the run in progress if there is one.
///
/// Doing the load here rather than inside the screen keeps the screen
/// synchronous — it is handed a game and draws it — and spares the player a
/// spinner on the way in.
Future<void> openBlockBlast(
  BuildContext context, {
  required GameStore store,
  required BestScores scores,
}) async {
  final saved =
      await store.load('blockblast', BlockGame.fromJson, slot: kBlockSlot);
  final best = await scores.best('blockblast');
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => BlockBlastScreen(
        initial: saved ?? BlockGame.newGame(Random().nextInt(1 << 31)),
        store: store,
        scores: scores,
        best: best,
      ),
    ),
  );
}

/// The playing screen.
class BlockBlastScreen extends StatefulWidget {
  /// Plays [initial].
  const BlockBlastScreen({
    required this.initial,
    this.store,
    this.scores,
    this.best = 0,
    super.key,
  });

  /// The game to play, new or resumed.
  final BlockGame initial;

  /// Where the game in progress is kept. Omitted in tests.
  final GameStore? store;

  /// Where the best score is kept. Omitted in tests.
  final BestScores? scores;

  /// The best score at the time the screen opened.
  final int best;

  @override
  State<BlockBlastScreen> createState() => _BlockBlastScreenState();
}

class _BlockBlastScreenState extends State<BlockBlastScreen> with GameMusic {
  late final BlockBlastGame _game = BlockBlastGame(widget.initial)
    ..addListener(_onGameChanged);
  final GlobalKey _boardKey = GlobalKey();
  final Random _seeds = Random();

  /// How far the carried piece is from the square it has snapped to.
  ///
  /// Kept here rather than on the game: it is a fact about where the board
  /// happens to be laid out on this screen, which is nothing the game should
  /// have an opinion about.
  final ValueNotifier<Offset> _carryCorrection =
      ValueNotifier<Offset>(Offset.zero);
  late int _best = widget.best;
  bool _announcedEnd = false;
  late int _seenCheer = _game.cheerTick;

  @override
  void initState() {
    super.initState();
    // A resumed game can already be over — the player may have closed the app
    // on the losing board rather than tapping through the dialog.
    if (_game.isOver) _endGame();
  }

  @override
  void dispose() {
    _game
      ..removeListener(_onGameChanged)
      ..dispose();
    _carryCorrection.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    unawaited(_persist());
    _celebrate();
    if (!_game.isOver || _announcedEnd) return;
    // The board finishes mid-build, so the dialog waits for the frame that
    // shows the final piece landing before covering it up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _endGame();
    });
  }

  /// Throws colour when the last placement earned it.
  ///
  /// From where it happened, in the colours the board is currently wearing:
  /// a cheer arriving from the wrong part of the screen, or in colours from
  /// some other set, reads as unrelated to what the player just did.
  void _celebrate() {
    if (_game.cheerTick == _seenCheer) return;
    _seenCheer = _game.cheerTick;
    final cue = CelebrationScope.maybeOf(context);
    if (cue == null) return;
    final colors = blockPaletteOf(context).pieces;
    if (_game.cheer == Cheer.sweep) {
      // An empty board belongs to the whole screen, not to a row of it.
      cue.fountain(colors: colors);
      return;
    }
    if (_game.cheer == Cheer.milestone) {
      // Fireworks rather than the fountain: a milestone is about the run as a
      // whole rather than the move that happened to cross it, and it should
      // not look like the board just did something.
      cue.fireworks(colors: colors);
      return;
    }
    final from = _whereItHappened();
    if (from == null) return;
    cue.burst(
      origin: from,
      colors: colors,
      count: _game.cheer == Cheer.bigClear ? 44 : 26,
    );
  }

  /// The middle of what just went out, as a fraction of the window.
  ///
  /// `null` when the board is not laid out, or when nothing was cleared.
  Offset? _whereItHappened() {
    final cells = _game.clearing;
    if (cells.isEmpty) return null;
    final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final cell = box.size.width / boardSize;
    var sum = Offset.zero;
    for (final coord in cells) {
      sum += Offset((coord.col + 0.5) * cell, (coord.row + 0.5) * cell);
    }
    final centre = box.localToGlobal(sum / cells.length.toDouble());
    final window = MediaQuery.sizeOf(context);
    return Offset(centre.dx / window.width, centre.dy / window.height);
  }

  /// Writes the run to its slot, or clears the slot once it is over — a
  /// finished game is not something to resume into.
  Future<void> _persist() async {
    final store = widget.store;
    if (store == null) return;
    if (_game.isOver) {
      await store.clear('blockblast', slot: kBlockSlot);
      return;
    }
    await store.save(_game.state, slot: kBlockSlot);
  }

  Future<void> _endGame() async {
    if (_announcedEnd) return;
    _announcedEnd = true;
    final score = _game.score;
    final beaten = await widget.scores?.record('blockblast', score) ?? false;
    if (!mounted) return;
    setState(() {
      if (beaten) _best = score;
    });
    if (beaten && mounted) {
      // The run's only real win, and it lands on a dialog with nothing left
      // to read, so it can have the whole screen.
      CelebrationScope.maybeOf(context)?.fountain(colors: kOkabeItoPieces);
    }
    await _showGameOver(score: score, beaten: beaten);
  }

  Future<void> _showGameOver({
    required int score,
    required bool beaten,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        key: const ValueKey<String>('game-over'),
        title: const Text('No moves left'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('$score points.'),
            const SizedBox(height: 4),
            Text(
              beaten ? 'A new best.' : 'Your best is $_best.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Navigator.of(context)
                ..pop()
                ..pop();
            },
            child: const Text('Back to menu'),
          ),
          FilledButton(
            key: const ValueKey<String>('play-again'),
            onPressed: () {
              Navigator.of(context).pop();
              _restart();
            },
            child: const Text('Play again'),
          ),
        ],
      ),
    );
  }

  /// Works out the best way to play the hand and puts it on the board.
  ///
  /// A second press takes it back down, so the button is its own way out
  /// rather than something the player has to make a move to be rid of.
  void _onHint() {
    if (_game.hint != null) {
      _game.clearHint();
      return;
    }
    if (_game.requestHint()) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Nothing left that fits anywhere.')),
      );
  }

  void _restart() {
    _announcedEnd = false;
    _game.restart(_seeds.nextInt(1 << 31));
  }

  Future<void> _confirmRestart() async {
    if (_game.state.board.isEmpty && _game.score == 0) return;
    final start = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Start again?'),
        content: Text(
          'This run is on ${_game.score} points and will be lost.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start again'),
          ),
        ],
      ),
    );
    if (start ?? false) _restart();
  }

  /// Follows the carried piece to [globalTopLeft], the top-left corner the
  /// pointer has it at.
  void _carryTo(Offset globalTopLeft) {
    _game.updateDrag(_anchorFor(globalTopLeft));
    _carryCorrection.value = _correctionFor(globalTopLeft);
  }

  /// How far the snapped square is from where the pointer has the piece.
  ///
  /// [Offset.zero] when the piece has not snapped anywhere, which leaves it
  /// following the pointer exactly — it is not going to land, so it should not
  /// pretend to be lining up.
  Offset _correctionFor(Offset globalTopLeft) {
    final settled = _game.anchor;
    final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (settled == null || box == null || !box.hasSize) return Offset.zero;
    final cell = box.size.width / boardSize;
    final target = box.localToGlobal(
      Offset(settled.col * cell, settled.row * cell),
    );
    return target - globalTopLeft;
  }

  /// The board square that [globalTopLeft] — the top-left corner of the piece
  /// being carried — is nearest to, or `null` when the board is not laid out.
  ///
  /// Rounds rather than truncates, so a piece nudged a little past a boundary
  /// snaps to the square it is mostly over. Coordinates off the board come
  /// back as they are; the engine refuses them, which is the same answer.
  Coord? _anchorFor(Offset globalTopLeft) {
    final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width == 0) return null;
    final local = box.globalToLocal(globalTopLeft);
    final cell = box.size.width / boardSize;
    return Coord((local.dy / cell).round(), (local.dx / cell).round());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Block Blast'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('hint'),
            icon: const Icon(Icons.lightbulb_outline),
            tooltip: 'Show the best way to play this hand',
            onPressed: _onHint,
          ),
          IconButton(
            key: const ValueKey<String>('restart'),
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Start again',
            onPressed: _confirmRestart,
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _game,
          builder: (BuildContext context, _) => _Dressed(
            score: _game.score,
            child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final beside = PlaySpace.from(constraints).hasRoomBeside;
              final board = _boardSide(constraints, beside: beside);
              return DragTarget<int>(
                onWillAcceptWithDetails: (_) => true,
                onMove: (DragTargetDetails<int> details) =>
                    _carryTo(details.offset),
                onLeave: (_) {
                  _game.updateDrag(null);
                  _carryCorrection.value = Offset.zero;
                },
                onAcceptWithDetails: (DragTargetDetails<int> details) {
                  _carryTo(details.offset);
                  _game.drop();
                  _carryCorrection.value = Offset.zero;
                },
                builder: (BuildContext context, _, _) => Column(
                  children: <Widget>[
                    _Header(game: _game, best: _best),
                    Expanded(
                      child: Center(
                        child: _Play(
                          beside: beside,
                          side: board,
                          board: Semantics(
                            label: 'Board',
                            value: '${_game.state.board.filledCount} of '
                                '$cellCount squares filled',
                            child: SizedBox(
                              key: _boardKey,
                              width: board,
                              height: board,
                              child: BlockBoardView(game: _game),
                            ),
                          ),
                          tray: HandTray(
                            game: _game,
                            boardCellSize: board / boardSize,
                            carryCorrection: _carryCorrection,
                            axis: beside ? Axis.vertical : Axis.horizontal,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// How wide the board can be.
  ///
  /// The tray is five half-cells across, so board and tray together want
  /// `1 + 5/16` of the board's own side, plus the gap between them — down the
  /// screen while the tray is under the board, and across it once the tray is
  /// beside it. Solving for the side that fits keeps the whole thing on screen
  /// rather than overflowing the column.
  ///
  /// Which of the two the tray is charged to is the whole reason for moving
  /// it. Stacked, the board is rationed by the height; on a landscape tablet
  /// that spends a dimension the window has not got and leaves half the width
  /// empty. Turning the tray sideways swaps which one is being rationed.
  static double _boardSide(BoxConstraints constraints, {required bool beside}) {
    const double trayShare = 5 / 16;
    const double gapShare = 0.05;
    const double withTray = 1 + trayShare + gapShare;
    const double padding = 24;
    const double headerHeight = 76;
    final width = constraints.maxWidth - padding;
    final height = constraints.maxHeight - headerHeight - padding;
    final fromWidth = beside ? width / withTray : width;
    final fromHeight = beside ? height / _withReach : height / withTray;
    return max(80, min(min(fromWidth, fromHeight), PlaySpace.maxBoardSide));
  }
}

/// How much room the hand placing a piece needs below the board, in cells.
///
/// A carried piece rides [kCarryLift] cells above the finger holding it, so
/// placing one in the bottom row puts the finger that far below the board's
/// bottom edge. Stacked, the tray is sitting there and the finger lands on it;
/// beside, there is nothing under the board but the edge of the screen, and a
/// drop into the last row would be a drag off the window — which reads as the
/// player changing their mind, so the piece goes back to the tray.
///
/// A little over the lift rather than exactly it, so the finger lands inside
/// that room rather than on its boundary.
const double _reachBelow = kCarryLift + 0.3;

/// What the board and the room below it want, as a share of the board's side.
const double _withReach = 1 + _reachBelow / boardSize;

/// The board and the hand it is played from, laid out whichever way fits.
///
/// Both arrangements are the same two children in the same order and differ
/// only in direction, so neither the board nor the tray has to know which one
/// it ended up in.
class _Play extends StatelessWidget {
  const _Play({
    required this.beside,
    required this.side,
    required this.board,
    required this.tray,
  });

  /// Whether the tray goes beside the board rather than under it.
  final bool beside;

  /// How wide the board is, which is what the gap is measured against.
  final double side;

  /// The board, already sized.
  final Widget board;

  /// The three pieces on offer.
  final Widget tray;

  @override
  Widget build(BuildContext context) {
    final gap = side * 0.05;
    if (beside) {
      // The empty box is the room a hand needs under the board — see
      // [_reachBelow]. It is part of what gets centred, so the board sits a
      // little above the middle and the space it needs is below it, which is
      // where the stacked layout happens to put the tray.
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[board, SizedBox(width: gap), tray],
          ),
          SizedBox(height: side * _reachBelow / boardSize),
        ],
      );
    }
    return SizedBox(
      width: side,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[board, SizedBox(height: gap), tray],
      ),
    );
  }
}

/// Puts the board in the colours a game on [score] is wearing.
///
/// The change is animated by [AnimatedTheme], which lerps theme extensions —
/// so [BlockPalette.lerp], written for nothing more than Material's own
/// light-to-dark transition, turns out to do the whole job.
///
/// This wraps the play area rather than the app, so only Block Blast's colours
/// move. The rest of Actufree stays where it is.
class _Dressed extends StatelessWidget {
  const _Dressed({required this.score, required this.child});

  final int score;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dressed = blockPaletteOf(
      context,
    ).copyWith(pieces: coloursFor(score).pieces);
    // Everything else the theme carries is kept: handing copyWith only the
    // new palette would quietly take Sudoku's with it, since it replaces the
    // whole extension set rather than merging into it.
    final extensions = theme.extensions.values
        .where((ThemeExtension<dynamic> e) => e is! BlockPalette)
        .toList()
      ..add(dressed);
    return AnimatedTheme(
      key: const ValueKey<String>('block-colours'),
      data: theme.copyWith(extensions: extensions),
      duration: kColourDrift,
      child: child,
    );
  }
}

/// The score, the best so far, and what the last clear was worth.
class _Header extends StatelessWidget {
  const _Header({required this.game, required this.best});

  final BlockBlastGame game;
  final int best;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The flash is stacked rather than placed beside the score: as a sibling
    // in a row it would take its width whether or not anything was showing,
    // and the score would sit permanently off-centre.
    return SizedBox(
      height: 76,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                '${game.score}',
                key: const ValueKey<String>('score'),
                style: tabularFigures(theme.textTheme.displaySmall),
              ),
              Text(
                best > 0 ? 'Best $best' : 'No best yet',
                style: tabularFigures(
                  theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          Positioned(right: 24, child: _ClearFlash(game: game)),
        ],
      ),
    );
  }
}

/// A note of what the last clear was worth, fading out after it.
///
/// Only shown for a clear. A placement that scores its four cells and nothing
/// else is not news, and a number appearing on every single move would stop
/// meaning anything.
class _ClearFlash extends StatefulWidget {
  const _ClearFlash({required this.game});

  final BlockBlastGame game;

  @override
  State<_ClearFlash> createState() => _ClearFlashState();
}

class _ClearFlashState extends State<_ClearFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late int _seenTick = widget.game.clearTick;

  static const Map<int, String> _names = <int, String>{
    2: 'Double',
    3: 'Triple',
    4: 'Quadruple',
  };

  @override
  void didUpdateWidget(covariant _ClearFlash oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tick = widget.game.clearTick;
    if (tick == _seenTick) return;
    _seenTick = tick;
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = widget.game.lastLines;
    return SizedBox(
      width: 110,
      child: AnimatedBuilder(
        animation: _fade,
        builder: (BuildContext context, _) {
          final t = _fade.value;
          if (t == 0 || t == 1) return const SizedBox.shrink();
          return Opacity(
            opacity: (1 - t).clamp(0, 1).toDouble(),
            child: Transform.translate(
              offset: Offset(0, -16 * t),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    '+${widget.game.lastPoints}',
                    style: tabularFigures(
                      theme.textTheme.titleLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_names[lines] != null)
                    Text(
                      _names[lines]!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
