import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';

import '../models/chess_models.dart';
import 'chess_pieces.dart';

class ChessBoardWidget extends StatefulWidget {
  final ch.Chess game;
  final BoardTheme theme;
  final bool flipBoard;
  final bool interactive;
  final ch.Color? allowedColor; // null = both colors allowed (Pass & Play)
  final bool showLegalMoves;
  final bool showCoordinates;
  final String? lastMoveFrom;
  final String? lastMoveTo;
  final void Function(String from, String to, String? promotion) onMove;

  const ChessBoardWidget({
    super.key,
    required this.game,
    required this.theme,
    this.flipBoard = false,
    this.interactive = true,
    this.allowedColor,
    this.showLegalMoves = true,
    this.showCoordinates = true,
    this.lastMoveFrom,
    this.lastMoveTo,
    required this.onMove,
  });

  @override
  State<ChessBoardWidget> createState() => _ChessBoardWidgetState();
}

class _ChessBoardWidgetState extends State<ChessBoardWidget> {
  static const _files = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];

  String? _selectedSquare;
  Map<String, List<ch.Move>> _legalTargets = {};

  @override
  void didUpdateWidget(covariant ChessBoardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.fen != widget.game.fen || !widget.interactive) {
      _selectedSquare = null;
      _legalTargets = {};
    }
  }

  bool _canControlPiece(ch.Piece? piece) {
    if (!widget.interactive || piece == null) return false;
    if (piece.color != widget.game.turn) return false;
    if (widget.allowedColor != null && piece.color != widget.allowedColor) {
      return false;
    }
    return true;
  }

  void _selectSquare(String sq) {
    final moves = widget.game.generate_moves({'square': sq});
    final grouped = <String, List<ch.Move>>{};
    for (final m in moves) {
      grouped.putIfAbsent(m.toAlgebraic, () => []).add(m);
    }
    setState(() {
      _selectedSquare = sq;
      _legalTargets = grouped;
    });
  }

  void _clearSelection() {
    if (_selectedSquare != null) {
      setState(() {
        _selectedSquare = null;
        _legalTargets = {};
      });
    }
  }

  Future<void> _attemptMove(String from, String to) async {
    final candidates = widget.game
        .generate_moves({'square': from})
        .where((m) => m.toAlgebraic == to)
        .toList();
    if (candidates.isEmpty) {
      _clearSelection();
      return;
    }

    String? promotion;
    final hasPromotion = candidates.any((m) => m.promotion != null);
    if (hasPromotion) {
      final moverColor = widget.game.turn == ch.Color.WHITE ? 'w' : 'b';
      promotion = await _showPromotionDialog(moverColor);
      if (!mounted) return;
      if (promotion == null) {
        _clearSelection();
        return;
      }
    }

    _clearSelection();
    widget.onMove(from, to, promotion);
  }

  Future<String?> _showPromotionDialog(String colorPrefix) {
    const options = [
      ('q', 'Queen'),
      ('r', 'Rook'),
      ('b', 'Bishop'),
      ('n', 'Knight'),
    ];
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Promote Pawn',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: options.map((opt) {
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.of(ctx).pop(opt.$1),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF383531),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChessPieceWidget(
                      pieceKey: '$colorPrefix${opt.$1}',
                      size: 42,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      opt.$2,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  String? _kingInCheckSquare() {
    if (!widget.game.in_check) return null;
    final turnColor = widget.game.turn;
    for (int rank = 0; rank < 8; rank++) {
      for (int file = 0; file < 8; file++) {
        final p = widget.game.board[(rank << 4) | file];
        if (p != null && p.type.name == 'k' && p.color == turnColor) {
          return '${_files[file]}${8 - rank}';
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final checkSquare = _kingInCheckSquare();

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sqSize = constraints.maxWidth / 8;

          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Column(
              children: List.generate(8, (visualRow) {
                final rankIdx = widget.flipBoard ? 7 - visualRow : visualRow;
                final rankLabel = '${8 - rankIdx}';
                return Row(
                  children: List.generate(8, (visualCol) {
                    final fileIdx = widget.flipBoard
                        ? 7 - visualCol
                        : visualCol;
                    final fileLabel = _files[fileIdx];
                    final sq = '$fileLabel$rankLabel';
                    final isLight = (rankIdx + fileIdx) % 2 == 0;
                    final piece = widget.game.board[(rankIdx << 4) | fileIdx];
                    final isSelected = _selectedSquare == sq;
                    final isLastMove =
                        sq == widget.lastMoveFrom || sq == widget.lastMoveTo;
                    final isLegalTarget = _legalTargets.containsKey(sq);
                    final isCheckSq = sq == checkSquare;

                    Color bg;
                    if (isSelected) {
                      bg = widget.theme.selectedSquare;
                    } else if (isLastMove) {
                      bg = isLight
                          ? widget.theme.lastMoveLight
                          : widget.theme.lastMoveDark;
                    } else {
                      bg = isLight
                          ? widget.theme.lightSquare
                          : widget.theme.darkSquare;
                    }

                    final coordColor = isLight
                        ? widget.theme.darkSquare
                        : widget.theme.lightSquare;

                    final pieceKey = piece == null
                        ? null
                        : '${piece.color == ch.Color.WHITE ? 'w' : 'b'}${piece.type.name}';

                    final canDrag = _canControlPiece(piece);

                    return DragTarget<String>(
                      onWillAcceptWithDetails: (details) =>
                          details.data != sq && widget.interactive,
                      onAcceptWithDetails: (details) {
                        _attemptMove(details.data, sq);
                      },
                      builder: (context, candidateData, _) {
                        final isHovering = candidateData.isNotEmpty;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (!widget.interactive) return;
                            if (_selectedSquare != null && isLegalTarget) {
                              _attemptMove(_selectedSquare!, sq);
                              return;
                            }
                            if (_selectedSquare == sq) {
                              _clearSelection();
                              return;
                            }
                            if (_canControlPiece(piece)) {
                              _selectSquare(sq);
                            } else {
                              _clearSelection();
                            }
                          },
                          child: Container(
                            width: sqSize,
                            height: sqSize,
                            decoration: BoxDecoration(
                              color: bg,
                              border: isHovering
                                  ? Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.75,
                                      ),
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // Red radial glow for king in check
                                if (isCheckSq)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        colors: [
                                          widget.theme.checkColor,
                                          widget.theme.checkColor.withValues(
                                            alpha: 0.55,
                                          ),
                                          Colors.transparent,
                                        ],
                                        stops: const [0.0, 0.5, 1.0],
                                      ),
                                    ),
                                  ),

                                // Coordinate labels inside edge squares
                                if (widget.showCoordinates && visualCol == 0)
                                  Positioned(
                                    top: 2,
                                    left: 3,
                                    child: Text(
                                      rankLabel,
                                      style: TextStyle(
                                        fontSize: sqSize * 0.21,
                                        fontWeight: FontWeight.w700,
                                        color: coordColor,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                if (widget.showCoordinates && visualRow == 7)
                                  Positioned(
                                    bottom: 2,
                                    right: 3,
                                    child: Text(
                                      fileLabel,
                                      style: TextStyle(
                                        fontSize: sqSize * 0.21,
                                        fontWeight: FontWeight.w700,
                                        color: coordColor,
                                        height: 1,
                                      ),
                                    ),
                                  ),

                                // Piece (draggable if allowed)
                                if (pieceKey != null)
                                  Center(
                                    child: canDrag
                                        ? Draggable<String>(
                                            data: sq,
                                            onDragStarted: () =>
                                                _selectSquare(sq),
                                            feedback: Material(
                                              color: Colors.transparent,
                                              child: Transform.scale(
                                                scale: 1.25,
                                                child: ChessPieceWidget(
                                                  pieceKey: pieceKey,
                                                  size: sqSize,
                                                ),
                                              ),
                                            ),
                                            childWhenDragging: Opacity(
                                              opacity: 0.25,
                                              child: ChessPieceWidget(
                                                pieceKey: pieceKey,
                                                size: sqSize * 0.92,
                                              ),
                                            ),
                                            child: ChessPieceWidget(
                                              pieceKey: pieceKey,
                                              size: sqSize * 0.92,
                                            ),
                                          )
                                        : ChessPieceWidget(
                                            pieceKey: pieceKey,
                                            size: sqSize * 0.92,
                                          ),
                                  ),

                                // Legal move dot or capture ring
                                if (widget.showLegalMoves && isLegalTarget)
                                  IgnorePointer(
                                    child: Center(
                                      child: piece == null
                                          ? Container(
                                              width: sqSize * 0.30,
                                              height: sqSize * 0.30,
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.19,
                                                ),
                                                shape: BoxShape.circle,
                                              ),
                                            )
                                          : Container(
                                              width: sqSize * 0.90,
                                              height: sqSize * 0.90,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.22),
                                                  width: sqSize * 0.085,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  }),
                );
              }),
            ),
          );
        },
      ),
    );
  }
}
