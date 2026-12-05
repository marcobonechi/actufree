import 'package:blockblast_engine/blockblast_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'block_game.dart';
import 'carried_piece.dart';
import 'piece_view.dart';

/// How far above the finger a carried piece rides, in board cells.
///
/// Without this the piece sits under the hand holding it, which is fine with a
/// mouse and useless on a phone. The pointer ends up outside the piece
/// entirely, which is why the screen puts its drag target around the whole
/// play area rather than around the board: hit-testing the board would make
/// the bottom rows unreachable.
const double kCarryLift = 0.9;

/// The three pieces on offer.
///
/// A piece is drawn small here and at full board size once picked up, which is
/// the same trick the commercial game uses: the tray stays compact, and what
/// you are carrying is exactly the size of the hole you are looking for.
class HandTray extends StatelessWidget {
  /// Draws [game]'s hand, sized against a board of [boardCellSize] cells.
  const HandTray({
    required this.game,
    required this.boardCellSize,
    required this.carryCorrection,
    this.axis = Axis.horizontal,
    super.key,
  });

  /// The game being played.
  final BlockBlastGame game;

  /// How big one cell of the board is.
  final double boardCellSize;

  /// How far a carried piece is from the square it has snapped to.
  final ValueListenable<Offset> carryCorrection;

  /// Which way the three slots run.
  ///
  /// Under the board on a phone, and beside it when the window is wide enough
  /// that stacking them is what was keeping the board small.
  final Axis axis;

  /// How big one block of a piece is while it sits in the tray.
  double get trayCellSize => boardCellSize / 2;

  /// The side of one slot: five blocks, the longest piece in the catalogue.
  double get slotSide => trayCellSize * 5;

  @override
  Widget build(BuildContext context) {
    final palette = blockPaletteOf(context);
    // Sized across the axis only: laid out in a row the tray still spreads
    // itself over the board's width, and laid out in a column it claims just
    // the one slot of width it needs beside the board.
    return SizedBox(
      width: axis == Axis.horizontal ? null : slotSide,
      height: axis == Axis.horizontal ? slotSide : null,
      child: Flex(
        direction: axis,
        mainAxisSize:
            axis == Axis.horizontal ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (var index = 0; index < handSize; index++)
            SizedBox(
              width: slotSide,
              height: slotSide,
              child: _Slot(
                key: ValueKey<String>('hand-slot-$index'),
                game: game,
                index: index,
                palette: palette,
                boardCellSize: boardCellSize,
                trayCellSize: trayCellSize,
                carryCorrection: carryCorrection,
              ),
            ),
        ],
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.game,
    required this.index,
    required this.palette,
    required this.boardCellSize,
    required this.trayCellSize,
    required this.carryCorrection,
    super.key,
  });

  final BlockBlastGame game;
  final int index;
  final BlockPalette palette;
  final double boardCellSize;
  final double trayCellSize;
  final ValueListenable<Offset> carryCorrection;

  @override
  Widget build(BuildContext context) {
    final piece = game.pieceAt(index);
    if (piece == null) return const SizedBox.expand();

    // A piece with nowhere to go is drawn grey and faded. It stays draggable:
    // being told a piece is dead is useful, being stopped from picking it up
    // and seeing why is not.
    final playable = game.fitsSomewhere(index);
    final color = playable
        ? palette.pieceColor(piece.paint)
        : palette.deadPiece;

    return Semantics(
      label: _describe(piece.shape),
      hint: playable
          ? 'Drag onto the board'
          : 'No longer fits anywhere on the board',
      child: Draggable<int>(
        data: index,
        dragAnchorStrategy: (_, _, _) => Offset(
          piece.shape.width * boardCellSize / 2,
          piece.shape.height * boardCellSize + kCarryLift * boardCellSize,
        ),
        feedback: CarriedPiece(
          shape: piece.shape,
          color: palette.pieceColor(piece.paint),
          cellSize: boardCellSize,
          correction: carryCorrection,
        ),
        childWhenDragging: const SizedBox.expand(),
        onDragStarted: () => game.startDrag(index),
        onDragEnd: (DraggableDetails details) {
          if (!details.wasAccepted) game.endDrag();
        },
        // The whole slot is the handle, not just the blocks drawn in it.
        // A 1x1 piece is half a board cell across — around 23 points on a
        // phone, against the 44 a fingertip actually needs — so grabbing one
        // by its own outline means missing it about as often as hitting it.
        //
        // A transparent ColoredBox rather than a bare SizedBox: an empty
        // SizedBox has nothing to hit-test against, so the padding around
        // the piece would stay as dead as it is now.
        child: SizedBox.expand(
          child: ColoredBox(
            color: Colors.transparent,
            child: Center(
              child: PieceView(
                shape: piece.shape,
                color: color,
                cellSize: trayCellSize,
                opacity: playable ? 1 : 0.55,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A shape in words, for a screen reader.
  ///
  /// Its size and footprint, which is what a player needs in order to know
  /// whether it will go where they are thinking of putting it. Naming the
  /// pieces — "the S", "the big L" — would be shorter but assumes a
  /// vocabulary the game never teaches.
  static String _describe(BlockShape shape) {
    if (shape.size == 1) return 'Single block';
    if (shape.width == 1) return 'Bar, ${shape.height} blocks tall';
    if (shape.height == 1) return 'Bar, ${shape.width} blocks wide';
    return '${shape.size}-block piece, '
        '${shape.width} wide and ${shape.height} tall';
  }
}
