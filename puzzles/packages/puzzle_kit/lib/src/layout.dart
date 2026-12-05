import 'package:flutter/widgets.dart';

/// How much room a game has been given to lay itself out in.
///
/// Read from the constraints a screen is handed rather than from the device,
/// which is the whole point of it. An iPad running the app in Split View is a
/// phone-shaped window on a tablet, and asking the device would dress it as a
/// tablet and overflow it; asking the window gets it right, and gets a phone
/// turned sideways right too without anything special being said about phones.
final class PlaySpace {
  const PlaySpace._(this.size);

  /// The space inside [constraints].
  ///
  /// Unbounded constraints collapse to zero, which lands in [compact] — the
  /// narrowest layout, and the one that fits anywhere.
  factory PlaySpace.from(BoxConstraints constraints) => PlaySpace._(
    Size(
      constraints.hasBoundedWidth ? constraints.maxWidth : 0,
      constraints.hasBoundedHeight ? constraints.maxHeight : 0,
    ),
  );

  /// The space itself.
  final Size size;

  /// Where a window stops being phone-shaped. Material's own boundary.
  ///
  /// Material's next one up is 840, and this deliberately does not use it:
  /// an 11-inch iPad is 834 points across in portrait, so the boundary meant
  /// to separate tablets from phones puts the commonest tablet on the phone
  /// side of itself. One boundary, at 600, keeps the answers honest.
  static const double mediumWidth = 600;

  /// Whether this is a phone, or a window the size of one.
  bool get isCompact => size.width < mediumWidth;

  /// Whether to put a game's controls beside its board rather than under it.
  ///
  /// Both tests matter, and for different reasons. A board stacked above its
  /// controls is rationed by the height, so moving them alongside only helps
  /// while there is width going spare — which a portrait tablet has not got,
  /// however big it is. And below [mediumWidth] there is not enough width to
  /// give any of it away, so a narrow window keeps the stack whichever way
  /// round it is.
  ///
  /// This is a landscape phone as well as a landscape tablet. It is the same
  /// problem at both sizes: the short dimension is the one being spent, and
  /// the controls should come out of the long one.
  bool get hasRoomBeside =>
      size.width >= mediumWidth && size.width > size.height;

  /// How wide a column of cards or prose may run.
  ///
  /// A menu is read rather than played, so it does not grow to fill a tablet:
  /// a line of text 900 points wide is harder to read than one at 460, not
  /// easier. It is allowed a little more room on a big screen so the cards do
  /// not look marooned, and no more than that.
  ///
  /// A ceiling, not a width. A window narrower than this gets all of it.
  double get readingWidth => isCompact ? 460 : 600;

  /// How big a square board may get, in points.
  ///
  /// Capped rather than simply filling the window. The games are played by
  /// dragging across the board, and past about this much a drag from one
  /// corner to the other stops being a flick of the wrist and becomes a
  /// reach — which is worse on a tablet, not better. 720 points is around
  /// 155mm on any current iPad, inside a comfortable hand span, and half
  /// again what a phone can show.
  static const double maxBoardSide = 720;
}

/// Centres [child] in a column no wider than the window can read comfortably.
///
/// What the menus and the start screens sit in. They are the screens with the
/// least to show, so they are the ones that look most like a phone app blown
/// up on a tablet — but the fix is a wider column, not a full-width one. A row
/// of buttons as wide as an iPad is a worse target than one at arm's reach of
/// the middle, and prose set to 900 points is harder to read, not easier.
class ReadingColumn extends StatelessWidget {
  /// Holds [child] to a comfortable width.
  const ReadingColumn({required this.child, super.key});

  /// What is being held.
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: PlaySpace.from(constraints).readingWidth,
            ),
            child: child,
          ),
    ),
  );
}
