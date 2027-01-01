import 'package:chess/chess.dart' as ch;
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_chess_app/engine/bot_engine.dart';

void main() {
  group('BotEngine 0x88 evaluation', () {
    test('starting position is roughly balanced (only small tempo bonus)', () {
      final game = ch.Chess();
      final score = BotEngine.evaluateBoard(game);
      expect(score.abs(), lessThanOrEqualTo(30));
    });

    test('detects material on rank 1-4 (regression for 0x88 bug)', () {
      // Remove White's queen on d1 (bottom half of board, index > 64 in 0x88!).
      final game = ch.Chess();
      game.remove('d1');
      final score = BotEngine.evaluateBoard(game);
      expect(score, lessThan(-700));
    });

    test('recognizes checkmate and stalemate scores', () {
      // Fool's mate position (White checkmated).
      final mate = ch.Chess();
      mate.move('f3');
      mate.move('e5');
      mate.move('g4');
      mate.move('Qh4#');
      expect(mate.in_checkmate, isTrue);
      expect(BotEngine.evaluateBoard(mate), equals(-BotEngine.mateScore));

      // Simple stalemate position.
      final stale = ch.Chess.fromFEN('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
      expect(stale.in_stalemate, isTrue);
      expect(BotEngine.evaluateBoard(stale), equals(0));
    });
  });

  group('BotEngine search', () {
    test('finds mate in 1 for White', () {
      // Black king trapped on h8, White queen on e1 delivers Qe8# (unblocked by Nf6).
      const fen = '7k/6pp/5N2/8/8/8/8/4Q2K w - - 0 1';
      final best = BotEngine.getBestMoveSync(fen: fen, depth: 2);
      expect(best, isNotNull);
      final testGame = ch.Chess.fromFEN(fen);
      testGame.move({
        'from': best!.from,
        'to': best.to,
        if (best.promotion != null) 'promotion': best.promotion,
      });
      expect(testGame.in_checkmate, isTrue);
    });

    test('finds mate in 1 for Black', () {
      // Fool's mate threat: White played f3 and g4 after 1...e5.
      const fen =
          'rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2';
      final best = BotEngine.getBestMoveSync(fen: fen, depth: 2);
      expect(best, isNotNull);
      expect(best!.from, 'd8');
      expect(best.to, 'h4');
    });

    test('captures free queen', () {
      const fen = '4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1';
      final best = BotEngine.getBestMoveSync(fen: fen, depth: 2);
      expect(best, isNotNull);
      expect(best!.from, 'e4');
      expect(best.to, 'd5');
    });

    test('handles pawn promotion', () {
      const fen = '4k3/P7/8/8/8/8/8/4K3 w - - 0 1';
      final best = BotEngine.getBestMoveSync(fen: fen, depth: 2);
      expect(best, isNotNull);
      expect(best!.from, 'a7');
      expect(best.to, 'a8');
      expect(best.promotion, equals('q'));
    });

    test('uses opening book on starting position', () {
      final best = BotEngine.getBestMoveSync(
        fen: ch.Chess.DEFAULT_POSITION,
        depth: 1,
        useOpeningBook: true,
        seed: 7,
      );
      expect(best, isNotNull);
      expect(
        BotEngine
            .openingBook['rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq'],
        contains('${best!.from}${best.to}'),
      );
    });

    test('every opening book entry contains valid legal moves', () {
      BotEngine.openingBook.forEach((key, uciList) {
        final fen = '$key - 0 1';
        final game = ch.Chess.fromFEN(fen);
        final legal = game
            .generate_moves()
            .map((m) => '${m.fromAlgebraic}${m.toAlgebraic}')
            .toSet();
        for (final uci in uciList) {
          expect(
            legal,
            contains(uci),
            reason: 'Illegal book move $uci for FEN $fen',
          );
        }
      });
    });

    test('varies moves across different seeds instead of repeating', () {
      const fen =
          'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3';
      final chosen = <String>{};
      for (int seed = 1; seed <= 25; seed++) {
        final move = BotEngine.getBestMoveSync(
          fen: fen,
          depth: 2,
          topMovePool: 5,
          maxPoolLossCp: 90,
          evalNoiseCp: 24,
          temperature: 52,
          styleName: 'aggressive',
          useOpeningBook: false,
          seed: seed * 1337,
        );
        expect(move, isNotNull);
        chosen.add('${move!.from}${move.to}');
      }
      expect(chosen.length, greaterThanOrEqualTo(2));
    });
  });
}
