import 'dart:math';

import 'package:flutter/material.dart';

import '../engine/bot_engine.dart';

class EvalBar extends StatelessWidget {
  final int evalCp; // From White's perspective
  final bool flipBoard;
  final double height;

  const EvalBar({
    super.key,
    required this.evalCp,
    required this.flipBoard,
    required this.height,
  });

  double _whiteShare() {
    if (evalCp.abs() >= BotEngine.mateScore - 500) {
      return evalCp > 0 ? 1.0 : 0.0;
    }
    // Smooth logistic mapping resembling Chess.com's eval bar.
    final pawns = evalCp / 100.0;
    final share = 0.5 + 0.5 * (2 / pi) * atan(pawns / 3.2);
    return share.clamp(0.04, 0.96);
  }

  String _label() {
    if (evalCp.abs() >= BotEngine.mateScore - 500) {
      final ply = (BotEngine.mateScore - evalCp.abs()).clamp(1, 99);
      final mateIn = ((ply + 1) ~/ 2);
      return 'M$mateIn';
    }
    final pawns = evalCp.abs() / 100.0;
    if (pawns < 0.05) return '0.0';
    return pawns.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final whiteRatio = _whiteShare();
    final isWhiteWinning = evalCp >= 0;
    final topColor = flipBoard
        ? const Color(0xFFECEAE4)
        : const Color(0xFF1F1D1B);
    final bottomColor = flipBoard
        ? const Color(0xFF1F1D1B)
        : const Color(0xFFECEAE4);
    final topFlex = ((flipBoard ? whiteRatio : (1 - whiteRatio)) * 1000)
        .round();
    final bottomFlex = 1000 - topFlex;

    return Container(
      width: 22,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.black54, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                flex: max(1, topFlex),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  color: topColor,
                ),
              ),
              Expanded(
                flex: max(1, bottomFlex),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  color: bottomColor,
                ),
              ),
            ],
          ),
          Align(
            alignment: (isWhiteWinning != flipBoard)
                ? Alignment.bottomCenter
                : Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _label(),
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: isWhiteWinning
                        ? const Color(0xFF1F1D1B)
                        : const Color(0xFFECEAE4),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
