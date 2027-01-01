import 'dart:isolate';
import 'dart:math';

import 'package:chess/chess.dart' as ch;

class EngineMove {
  final String from;
  final String to;
  final String? promotion;
  final String? san;
  final int scoreCp; // From White's perspective

  const EngineMove({
    required this.from,
    required this.to,
    this.promotion,
    this.san,
    this.scoreCp = 0,
  });
}

class _SearchRequest {
  final String fen;
  final int depth;
  final int maxThinkMs;
  final double blunderChance;
  final int topMovePool;
  final int maxPoolLossCp;
  final int evalNoiseCp;
  final double temperature;
  final String styleName;
  final bool useOpeningBook;
  final bool useQuiescence;
  final int seed;

  const _SearchRequest({
    required this.fen,
    required this.depth,
    required this.maxThinkMs,
    required this.blunderChance,
    required this.topMovePool,
    required this.maxPoolLossCp,
    required this.evalNoiseCp,
    required this.temperature,
    required this.styleName,
    required this.useOpeningBook,
    required this.useQuiescence,
    required this.seed,
  });
}

class BotEngine {
  static const int mateScore = 100000;
  static const int infScore = 1000000;

  static const Map<String, int> _pieceValues = {
    'p': 100,
    'n': 320,
    'b': 335,
    'r': 500,
    'q': 900,
    'k': 20000,
  };

  // Piece-square tables oriented from White's perspective (index 0 = a8, 63 = h1).
  static const List<int> _pawnTable = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    12,
    12,
    22,
    34,
    34,
    22,
    12,
    12,
    6,
    6,
    12,
    28,
    28,
    12,
    6,
    6,
    0,
    0,
    4,
    24,
    24,
    4,
    0,
    0,
    6,
    -4,
    -8,
    2,
    2,
    -8,
    -4,
    6,
    6,
    12,
    12,
    -20,
    -20,
    12,
    12,
    6,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ];

  static const List<int> _knightTable = [
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
    -40,
    -20,
    0,
    0,
    0,
    0,
    -20,
    -40,
    -30,
    0,
    12,
    18,
    18,
    12,
    0,
    -30,
    -30,
    6,
    18,
    24,
    24,
    18,
    6,
    -30,
    -30,
    0,
    18,
    24,
    24,
    18,
    0,
    -30,
    -30,
    6,
    12,
    18,
    18,
    12,
    6,
    -30,
    -40,
    -20,
    0,
    6,
    6,
    0,
    -20,
    -40,
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
  ];

  static const List<int> _bishopTable = [
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    8,
    12,
    12,
    8,
    0,
    -10,
    -10,
    6,
    8,
    14,
    14,
    8,
    6,
    -10,
    -10,
    0,
    12,
    14,
    14,
    12,
    0,
    -10,
    -10,
    10,
    10,
    10,
    10,
    10,
    10,
    -10,
    -10,
    6,
    0,
    0,
    0,
    0,
    6,
    -10,
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
  ];

  static const List<int> _rookTable = [
    0,
    0,
    2,
    4,
    4,
    2,
    0,
    0,
    8,
    12,
    12,
    12,
    12,
    12,
    12,
    8,
    -4,
    0,
    0,
    0,
    0,
    0,
    0,
    -4,
    -4,
    0,
    0,
    0,
    0,
    0,
    0,
    -4,
    -4,
    0,
    0,
    0,
    0,
    0,
    0,
    -4,
    -4,
    0,
    0,
    0,
    0,
    0,
    0,
    -4,
    -4,
    0,
    0,
    0,
    0,
    0,
    0,
    -4,
    0,
    0,
    0,
    8,
    8,
    0,
    0,
    0,
  ];

  static const List<int> _queenTable = [
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    5,
    5,
    5,
    5,
    0,
    -10,
    -5,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    0,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    -10,
    5,
    5,
    5,
    5,
    5,
    0,
    -10,
    -10,
    0,
    5,
    0,
    0,
    0,
    0,
    -10,
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
  ];

  static const List<int> _kingMidTable = [
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -20,
    -30,
    -30,
    -40,
    -40,
    -30,
    -30,
    -20,
    -10,
    -20,
    -20,
    -20,
    -20,
    -20,
    -20,
    -10,
    20,
    20,
    0,
    0,
    0,
    0,
    20,
    20,
    20,
    32,
    10,
    0,
    0,
    10,
    32,
    20,
  ];

  static const List<int> _kingEndTable = [
    -50,
    -40,
    -30,
    -20,
    -20,
    -30,
    -40,
    -50,
    -30,
    -20,
    -10,
    0,
    0,
    -10,
    -20,
    -30,
    -30,
    -10,
    20,
    30,
    30,
    20,
    -10,
    -30,
    -30,
    -10,
    30,
    40,
    40,
    30,
    -10,
    -30,
    -30,
    -10,
    30,
    40,
    40,
    30,
    -10,
    -30,
    -30,
    -10,
    20,
    30,
    30,
    20,
    -10,
    -30,
    -30,
    -30,
    0,
    0,
    0,
    0,
    -30,
    -30,
    -50,
    -30,
    -30,
    -30,
    -30,
    -30,
    -30,
    -50,
  ];

  // Rich opening book keyed by "<board> <turn> <castling>".
  static const Map<String, List<String>> openingBook = {
    // Starting position — varied first moves!
    'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq': [
      'e2e4',
      'd2d4',
      'g1f3',
      'c2c4',
      'g2g3',
      'b2b3',
      'f2f4',
    ],
    // Responses to 1.e4
    'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq': [
      'e7e5',
      'c7c5',
      'e7e6',
      'c7c6',
      'd7d5',
      'd7d6',
      'g7g6',
    ],
    // Responses to 1.d4
    'rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b KQkq': [
      'd7d5',
      'g8f6',
      'e7e6',
      'f7f5',
      'g7g6',
    ],
    // Responses to 1.Nf3
    'rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b KQkq': [
      'd7d5',
      'g8f6',
      'c7c5',
      'g7g6',
    ],
    // Responses to 1.c4 (English)
    'rnbqkbnr/pppppppp/8/8/2P5/8/PP1PPPPP/RNBQKBNR b KQkq': [
      'e7e5',
      'c7c5',
      'g8f6',
      'e7e6',
    ],
    // Responses to 1.g3 / 1.b3 / 1.f4
    'rnbqkbnr/pppppppp/8/8/8/6P1/PPPPPP1P/RNBQKBNR b KQkq': [
      'd7d5',
      'e7e5',
      'g8f6',
      'c7c5',
    ],
    'rnbqkbnr/pppppppp/8/8/8/1P6/P1PPPPPP/RNBQKBNR b KQkq': [
      'e7e5',
      'd7d5',
      'g8f6',
    ],
    'rnbqkbnr/pppppppp/8/8/5P2/8/PPPPP1PP/RNBQKBNR b KQkq': [
      'd7d5',
      'g8f6',
      'e7e5',
    ],
    // 1.e4 e5
    'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'g1f3',
      'f1c4',
      'b1c3',
      'f2f4',
      'd2d4',
    ],
    'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq': [
      'b8c6',
      'g8f6',
      'd7d6',
    ],
    'rnbqkbnr/pppp1ppp/8/4p3/2B1P3/8/PPPP1PPP/RNBQK1NR b KQkq': [
      'g8f6',
      'f8c5',
      'b8c6',
    ],
    'rnbqkbnr/pppp1ppp/8/4p3/4PP2/8/PPPP2PP/RNBQKBNR b KQkq': [
      'e5f4',
      'f8c5',
      'd7d5',
    ],
    // 1.e4 e5 2.Nf3 Nc6
    'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq': [
      'f1b5',
      'f1c4',
      'd2d4',
      'b1c3',
    ],
    // Italian Game
    'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq': [
      'f8c5',
      'g8f6',
      'f8e7',
    ],
    'r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq': [
      'c2c3',
      'd2d3',
      'e1g1',
      'b2b4',
      'b1c3',
    ],
    'r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq': [
      'd2d3',
      'f3g5',
      'd2d4',
      'e1g1',
    ],
    // Ruy Lopez
    'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R b KQkq': [
      'a7a6',
      'g8f6',
      'f8c5',
      'd7d6',
    ],
    'r1bqkbnr/1ppp1ppp/p1n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R w KQkq': [
      'b5a4',
      'b5c6',
    ],
    // Scotch Game
    'r1bqkbnr/pppp1ppp/2n5/4p3/3PP3/5N2/PPP2PPP/RNBQKB1R b KQkq': [
      'e5d4',
      'd7d6',
    ],
    // Sicilian (1.e4 c5)
    'rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'g1f3',
      'b1c3',
      'c2c3',
      'd2d4',
    ],
    'rnbqkbnr/pp1ppppp/8/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq': [
      'd7d6',
      'b8c6',
      'e7e6',
      'g7g6',
    ],
    'rnbqkbnr/pp1ppppp/8/2p5/4P3/2P5/PP1P1PPP/RNBQKBNR b KQkq': [
      'g8f6',
      'd7d5',
      'e7e6',
    ],
    'rnbqkbnr/pp1ppppp/8/2p5/4P3/2N5/PPPP1PPP/R1BQKBNR b KQkq': [
      'b8c6',
      'e7e6',
      'd7d6',
      'g7g6',
    ],
    'rnbqkbnr/pp2pppp/3p4/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq': [
      'd2d4',
      'f1b5',
      'c2c3',
    ],
    'r1bqkbnr/pp1ppppp/2n5/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq': [
      'd2d4',
      'f1b5',
      'c2c3',
    ],
    // Caro-Kann (1.e4 c6)
    'rnbqkbnr/pp1ppppp/2p5/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'd2d4',
      'b1c3',
      'g1f3',
      'c2c4',
    ],
    'rnbqkbnr/pp1ppppp/2p5/8/3PP3/8/PPP2PPP/RNBQKBNR b KQkq': ['d7d5'],
    'rnbqkbnr/pp2pppp/2p5/3p4/3PP3/8/PPP2PPP/RNBQKBNR w KQkq': [
      'b1c3',
      'e4e5',
      'e4d5',
      'b1d2',
    ],
    // French (1.e4 e6)
    'rnbqkbnr/pppp1ppp/4p3/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'd2d4',
      'g1f3',
      'b1c3',
      'd2d3',
    ],
    'rnbqkbnr/pppp1ppp/4p3/8/3PP3/8/PPP2PPP/RNBQKBNR b KQkq': ['d7d5'],
    'rnbqkbnr/ppp2ppp/4p3/3p4/3PP3/8/PPP2PPP/RNBQKBNR w KQkq': [
      'b1c3',
      'e4e5',
      'e4d5',
      'b1d2',
    ],
    // Scandinavian (1.e4 d5)
    'rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': ['e4d5', 'b1c3'],
    'rnbqkbnr/ppp1pppp/8/3P4/8/8/PPPP1PPP/RNBQKBNR b KQkq': ['d8d5', 'g8f6'],
    // Modern / Pirc
    'rnbqkbnr/ppp1pppp/3p4/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'd2d4',
      'g1f3',
      'b1c3',
    ],
    'rnbqkbnr/pppppp1p/6p1/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq': [
      'd2d4',
      'g1f3',
      'b1c3',
    ],
    // Queen's Gambit / London (1.d4 d5)
    'rnbqkbnr/ppp1pppp/8/3p4/3P4/8/PPP1PPPP/RNBQKBNR w KQkq': [
      'c2c4',
      'g1f3',
      'c1f4',
      'b1c3',
    ],
    'rnbqkbnr/ppp1pppp/8/3p4/2PP4/8/PP2PPPP/RNBQKBNR b KQkq': [
      'e7e6',
      'c7c6',
      'd5c4',
      'g8f6',
    ],
    'rnbqkbnr/ppp1pppp/8/3p4/3P1B2/8/PPP1PPPP/RN1QKBNR b KQkq': [
      'g8f6',
      'c7c5',
      'e7e6',
      'c7c6',
    ],
    // 1.d4 Nf6
    'rnbqkb1r/pppppppp/5n2/8/3P4/8/PPP1PPPP/RNBQKBNR w KQkq': [
      'c2c4',
      'g1f3',
      'c1f4',
      'c1g5',
    ],
    'rnbqkb1r/pppppppp/5n2/8/2PP4/8/PP2PPPP/RNBQKBNR b KQkq': [
      'e7e6',
      'g7g6',
      'c7c5',
      'e7e5',
    ],
    'rnbqkb1r/pppp1ppp/4pn2/8/2PP4/8/PP2PPPP/RNBQKBNR w KQkq': [
      'b1c3',
      'g1f3',
      'g2g3',
    ],
    'rnbqkb1r/pppppp1p/5np1/8/2PP4/8/PP2PPPP/RNBQKBNR w KQkq': [
      'b1c3',
      'g1f3',
      'g2g3',
    ],
    // Dutch (1.d4 f5)
    'rnbqkbnr/ppppp1pp/8/5p2/3P4/8/PPP1PPPP/RNBQKBNR w KQkq': [
      'c2c4',
      'g1f3',
      'g2g3',
      'c1f4',
    ],
  };

  /// Evaluate position strictly across all 64 valid squares of `chess.dart`'s 0x88 board.
  /// Returns centipawns from **White's** perspective (+ favors White, - favors Black).
  static int evaluateBoard(ch.Chess game) {
    if (game.in_checkmate) {
      return game.turn == ch.Color.WHITE ? -mateScore : mateScore;
    }
    if (game.in_draw ||
        game.in_stalemate ||
        game.in_threefold_repetition ||
        game.insufficient_material) {
      return 0;
    }

    int score = 0;
    int whiteBishops = 0;
    int blackBishops = 0;
    int nonPawnMaterial = 0;

    final whitePawnFiles = List<int>.filled(8, 0);
    final blackPawnFiles = List<int>.filled(8, 0);

    // Count phase first (for king middlegame/endgame interpolation).
    for (int rank = 0; rank < 8; rank++) {
      for (int file = 0; file < 8; file++) {
        final piece = game.board[(rank << 4) | file];
        if (piece == null) continue;
        if (piece.type.name != 'p' && piece.type.name != 'k') {
          nonPawnMaterial += _pieceValues[piece.type.name] ?? 0;
        }
      }
    }
    final isEndgame = nonPawnMaterial <= 2600;

    for (int rank = 0; rank < 8; rank++) {
      for (int file = 0; file < 8; file++) {
        final piece = game.board[(rank << 4) | file];
        if (piece == null) continue;

        final isWhite = piece.color == ch.Color.WHITE;
        final sq64 = rank * 8 + file; // 0 = a8, 63 = h1
        final pstIdx = isWhite ? sq64 : ((7 - rank) * 8 + file);

        final t = piece.type.name;
        final val = _pieceValues[t] ?? 0;
        int pos = 0;

        switch (t) {
          case 'p':
            pos = _pawnTable[pstIdx];
            if (isWhite) {
              whitePawnFiles[file]++;
            } else {
              blackPawnFiles[file]++;
            }
            break;
          case 'n':
            pos = _knightTable[pstIdx];
            break;
          case 'b':
            pos = _bishopTable[pstIdx];
            if (isWhite) {
              whiteBishops++;
            } else {
              blackBishops++;
            }
            break;
          case 'r':
            pos = _rookTable[pstIdx];
            break;
          case 'q':
            pos = _queenTable[pstIdx];
            break;
          case 'k':
            pos = isEndgame ? _kingEndTable[pstIdx] : _kingMidTable[pstIdx];
            break;
        }

        final pieceTotal = val + pos;
        score += isWhite ? pieceTotal : -pieceTotal;
      }
    }

    // Bishop pair bonus.
    if (whiteBishops >= 2) score += 35;
    if (blackBishops >= 2) score -= 35;

    // Penalize doubled pawns mildly.
    for (int f = 0; f < 8; f++) {
      if (whitePawnFiles[f] > 1) score -= 14 * (whitePawnFiles[f] - 1);
      if (blackPawnFiles[f] > 1) score += 14 * (blackPawnFiles[f] - 1);
    }

    // Slight tempo bonus for side to move.
    score += game.turn == ch.Color.WHITE ? 8 : -8;

    return score;
  }

  /// Asynchronous move search on a background isolate so the UI never freezes.
  static Future<EngineMove?> getBestMoveAsync({
    required String fen,
    required int depth,
    int maxThinkMs = 1200,
    double blunderChance = 0.0,
    int topMovePool = 1,
    int maxPoolLossCp = 0,
    int evalNoiseCp = 0,
    double temperature = 0.0,
    String styleName = 'balanced',
    bool useOpeningBook = true,
    bool useQuiescence = true,
  }) {
    final seed =
        DateTime.now().microsecondsSinceEpoch ^
        Random.secure().nextInt(1 << 30);
    final req = _SearchRequest(
      fen: fen,
      depth: depth,
      maxThinkMs: maxThinkMs,
      blunderChance: blunderChance,
      topMovePool: topMovePool,
      maxPoolLossCp: maxPoolLossCp,
      evalNoiseCp: evalNoiseCp,
      temperature: temperature,
      styleName: styleName,
      useOpeningBook: useOpeningBook,
      useQuiescence: useQuiescence,
      seed: seed,
    );
    return Isolate.run(() => _searchBestMove(req));
  }

  /// Fast synchronous search (useful for unit tests).
  static EngineMove? getBestMoveSync({
    required String fen,
    required int depth,
    int maxThinkMs = 1500,
    double blunderChance = 0.0,
    int topMovePool = 1,
    int maxPoolLossCp = 0,
    int evalNoiseCp = 0,
    double temperature = 0.0,
    String styleName = 'balanced',
    bool useOpeningBook = false,
    bool useQuiescence = true,
    int seed = 42,
  }) {
    return _searchBestMove(
      _SearchRequest(
        fen: fen,
        depth: depth,
        maxThinkMs: maxThinkMs,
        blunderChance: blunderChance,
        topMovePool: topMovePool,
        maxPoolLossCp: maxPoolLossCp,
        evalNoiseCp: evalNoiseCp,
        temperature: temperature,
        styleName: styleName,
        useOpeningBook: useOpeningBook,
        useQuiescence: useQuiescence,
        seed: seed,
      ),
    );
  }

  /// Asynchronous position evaluation for the live Chess.com-style eval bar.
  static Future<int> evaluatePositionAsync(String fen, {int depth = 2}) {
    return Isolate.run(() {
      final game = ch.Chess.fromFEN(fen);
      if (game.in_checkmate) {
        return game.turn == ch.Color.WHITE ? -mateScore : mateScore;
      }
      if (game.in_draw ||
          game.in_stalemate ||
          game.in_threefold_repetition ||
          game.insufficient_material) {
        return 0;
      }
      final sw = Stopwatch()..start();
      final maximizing = game.turn == ch.Color.WHITE;
      return _alphaBeta(
        game,
        depth: depth,
        ply: 0,
        alpha: -infScore,
        beta: infScore,
        maximizing: maximizing,
        useQuiescence: true,
        deadlineMs: 320,
        stopwatch: sw,
      );
    });
  }

  static String? _lookupBookMove(String fen, String styleName, Random rng) {
    final parts = fen.split(' ');
    if (parts.length < 3) return null;
    final key = '${parts[0]} ${parts[1]} ${parts[2]}';
    final candidates = openingBook[key];
    if (candidates == null || candidates.isEmpty) return null;

    // Give each bot style a slightly distinct opening preference while keeping full variety.
    const aggressiveLines = {
      'e2e4',
      'f2f4',
      'c7c5',
      'f7f5',
      'b2b4',
      'f3g5',
      'd2d4',
      'g7g6',
    };
    const solidLines = {
      'd2d4',
      'g1f3',
      'c2c4',
      'c7c6',
      'e7e6',
      'd7d5',
      'c1f4',
      'e1g1',
      'd2d3',
      'c2c3',
    };

    final weights = <double>[];
    for (final uci in candidates) {
      double w = 1.0;
      if (styleName == 'aggressive' && aggressiveLines.contains(uci)) {
        w = 2.4;
      } else if (styleName == 'solid' && solidLines.contains(uci)) {
        w = 2.3;
      } else if (styleName == 'tactical' &&
          (aggressiveLines.contains(uci) || uci == 'g1f3')) {
        w = 1.8;
      } else if (styleName == 'beginner') {
        w = 1.0 + rng.nextDouble() * 1.5;
      }
      weights.add(w);
    }

    final total = weights.fold(0.0, (a, b) => a + b);
    double r = rng.nextDouble() * total;
    for (int i = 0; i < candidates.length; i++) {
      r -= weights[i];
      if (r <= 0) return candidates[i];
    }
    return candidates.last;
  }

  /// Personality bonus from the **mover's** perspective (in centipawns).
  static int _styleMoveBonus(ch.Move m, String san, String styleName) {
    final isCheck = san.contains('+') || san.contains('#');
    final isCapture = m.captured != null;
    final isCastle =
        (m.flags & ch.Chess.BITS_KSIDE_CASTLE) != 0 ||
        (m.flags & ch.Chess.BITS_QSIDE_CASTLE) != 0;
    final isCenter = const {
      'd4',
      'e4',
      'd5',
      'e5',
      'c4',
      'c5',
    }.contains(m.toAlgebraic);
    final piece = m.piece.name;

    switch (styleName) {
      case 'aggressive':
        int b = 0;
        if (isCheck) b += 28;
        if (isCapture) b += 14;
        if (piece == 'q' || piece == 'b' || piece == 'n') b += 8;
        if (isCenter) b += 6;
        return b;
      case 'solid':
        int b = 0;
        if (isCastle) b += 34;
        if (isCenter) b += 14;
        if (piece == 'n' || piece == 'b') b += 10;
        if (piece == 'q' && !isCapture) b -= 6;
        return b;
      case 'tactical':
        int b = 0;
        if (isCheck) b += 20;
        if (isCapture) b += 10;
        if (piece == 'n' || piece == 'b') b += 8;
        if (isCastle) b += 12;
        return b;
      case 'beginner':
        int b = 0;
        if (isCapture) b += 16;
        if (isCheck) b += 10;
        return b;
      default:
        return isCastle ? 8 : 0;
    }
  }

  static EngineMove? _searchBestMove(_SearchRequest req) {
    final game = ch.Chess.fromFEN(req.fen);
    final rawMoves = game.generate_moves();
    if (rawMoves.isEmpty) return null;

    final rng = Random(req.seed);

    // 1. Expanded opening book with personality weighting.
    if (req.useOpeningBook) {
      final bookUci = _lookupBookMove(req.fen, req.styleName, rng);
      if (bookUci != null && bookUci.length >= 4) {
        final from = bookUci.substring(0, 2);
        final to = bookUci.substring(2, 4);
        final promo = bookUci.length > 4 ? bookUci.substring(4, 5) : null;
        for (final m in rawMoves) {
          if (m.fromAlgebraic == from && m.toAlgebraic == to) {
            final san = game.move_to_san(m);
            return EngineMove(
              from: from,
              to: to,
              promotion: promo ?? m.promotion?.name,
              san: san,
              scoreCp: evaluateBoard(game),
            );
          }
        }
      }
    }

    // 2. Occasional blunder chance for lower-rated bots.
    if (req.blunderChance > 0 && rng.nextDouble() < req.blunderChance) {
      final pick = rawMoves[rng.nextInt(rawMoves.length)];
      final san = game.move_to_san(pick);
      return EngineMove(
        from: pick.fromAlgebraic,
        to: pick.toAlgebraic,
        promotion: pick.promotion?.name,
        san: san,
        scoreCp: 0,
      );
    }

    final maximizing = game.turn == ch.Color.WHITE;
    final stopwatch = Stopwatch()..start();

    // Shuffle before ordering so equal-priority moves vary every game.
    rawMoves.shuffle(rng);
    final orderedRoot = _orderMoves(rawMoves);

    // Use a Multi-PV-safe root window whenever we want realistic variety among top moves.
    final wantVariety =
        req.topMovePool > 1 || req.maxPoolLossCp > 0 || req.temperature > 0;
    final rootMargin = max(req.maxPoolLossCp + 45, 130);

    List<_ScoredMove> bestResults = [];

    // 3. Iterative deepening from depth 1 up to target depth within time budget.
    for (int currentDepth = 1; currentDepth <= req.depth; currentDepth++) {
      final currentScores = <_ScoredMove>[];
      int bestRaw = maximizing ? -infScore : infScore;
      bool timedOut = false;

      for (final move in orderedRoot) {
        if (currentDepth > 1 &&
            stopwatch.elapsedMilliseconds >= req.maxThinkMs) {
          timedOut = true;
          break;
        }
        final san = game.move_to_san(move);
        game.make_move(move);

        // Keep root alpha/beta wide enough so candidate pool moves get accurate scores
        // instead of fail-low clamped upper bounds.
        final int alpha = wantVariety
            ? (maximizing ? max(-infScore, bestRaw - rootMargin) : -infScore)
            : (maximizing ? bestRaw : -infScore);
        final int beta = wantVariety
            ? (maximizing ? infScore : min(infScore, bestRaw + rootMargin))
            : (maximizing ? infScore : bestRaw);

        final rawScore = _alphaBeta(
          game,
          depth: currentDepth - 1,
          ply: 1,
          alpha: alpha,
          beta: beta,
          maximizing: !maximizing,
          useQuiescence: req.useQuiescence,
          deadlineMs: req.maxThinkMs,
          stopwatch: stopwatch,
        );
        game.undo_move();

        currentScores.add(_ScoredMove(move: move, san: san, score: rawScore));

        if (maximizing) {
          if (rawScore > bestRaw) bestRaw = rawScore;
        } else {
          if (rawScore < bestRaw) bestRaw = rawScore;
        }
      }

      if (!timedOut || currentScores.isNotEmpty) {
        currentScores.sort(
          (a, b) => maximizing
              ? b.score.compareTo(a.score)
              : a.score.compareTo(b.score),
        );
        if (!timedOut) {
          bestResults = currentScores;
          orderedRoot
            ..clear()
            ..addAll(bestResults.map((e) => e.move));
        } else if (bestResults.isEmpty) {
          bestResults = currentScores;
        }
      }

      if (bestResults.isNotEmpty &&
          bestResults.first.score.abs() >= mateScore - 20) {
        break; // Forced mate already found.
      }
      if (stopwatch.elapsedMilliseconds >= req.maxThinkMs) {
        break;
      }
    }

    if (bestResults.isEmpty) return null;

    final chosen = _selectMoveWithPersonality(
      bestResults,
      maximizing,
      req,
      rng,
    );

    return EngineMove(
      from: chosen.move.fromAlgebraic,
      to: chosen.move.toAlgebraic,
      promotion: chosen.move.promotion?.name,
      san: chosen.san,
      scoreCp: chosen.score,
    );
  }

  static _ScoredMove _selectMoveWithPersonality(
    List<_ScoredMove> sortedResults,
    bool maximizing,
    _SearchRequest req,
    Random rng,
  ) {
    final top = sortedResults.first;
    // Always play a forced mate immediately regardless of personality/noise.
    if (top.score.abs() >= mateScore - 20) {
      return top;
    }

    // Apply per-bot style bonus and subtle evaluation noise to produce distinct playstyles.
    final ranked = sortedResults.map((sm) {
      final rawForMover = maximizing ? sm.score : -sm.score;
      final styleBonus = _styleMoveBonus(sm.move, sm.san, req.styleName);
      final noise = req.evalNoiseCp > 0
          ? ((rng.nextDouble() + rng.nextDouble() - 1.0) * req.evalNoiseCp)
                .round()
          : 0;
      return (item: sm, moverScore: rawForMover + styleBonus + noise);
    }).toList();

    ranked.sort((a, b) => b.moverScore.compareTo(a.moverScore));

    final bestMoverScore = ranked.first.moverScore;
    final poolLimit = min(max(1, req.topMovePool), ranked.length);

    // Deterministic mode when no variety parameters are enabled (used by tactical unit tests).
    if (poolLimit == 1 || (req.maxPoolLossCp <= 0 && req.temperature <= 0)) {
      return ranked.first.item;
    }

    final candidates = ranked.take(poolLimit).where((entry) {
      if (req.maxPoolLossCp <= 0) return true;
      return (bestMoverScore - entry.moverScore) <= req.maxPoolLossCp;
    }).toList();

    if (candidates.length <= 1) {
      return candidates.isEmpty ? ranked.first.item : candidates.first.item;
    }

    // Softmax weighted pick so stronger moves stay favored while avoiding robotic repetition.
    if (req.temperature <= 0) {
      return candidates[rng.nextInt(candidates.length)].item;
    }

    final weights = candidates
        .map((c) => exp((c.moverScore - bestMoverScore) / req.temperature))
        .toList();
    final total = weights.fold(0.0, (a, b) => a + b);
    double pick = rng.nextDouble() * total;
    for (int i = 0; i < candidates.length; i++) {
      pick -= weights[i];
      if (pick <= 0) return candidates[i].item;
    }
    return candidates.first.item;
  }

  static int _alphaBeta(
    ch.Chess game, {
    required int depth,
    required int ply,
    required int alpha,
    required int beta,
    required bool maximizing,
    required bool useQuiescence,
    required int deadlineMs,
    required Stopwatch stopwatch,
  }) {
    if (game.in_checkmate) {
      return maximizing ? -(mateScore - ply) : (mateScore - ply);
    }
    if (game.in_draw ||
        game.in_stalemate ||
        game.in_threefold_repetition ||
        game.insufficient_material) {
      return 0;
    }

    if (depth <= 0 || stopwatch.elapsedMilliseconds >= deadlineMs) {
      if (useQuiescence && stopwatch.elapsedMilliseconds < deadlineMs) {
        return _quiescence(game, alpha, beta, maximizing, 2);
      }
      return evaluateBoard(game);
    }

    final moves = _orderMoves(game.generate_moves());
    if (moves.isEmpty) {
      return evaluateBoard(game);
    }

    if (maximizing) {
      int value = -infScore;
      for (final move in moves) {
        game.make_move(move);
        final score = _alphaBeta(
          game,
          depth: depth - 1,
          ply: ply + 1,
          alpha: alpha,
          beta: beta,
          maximizing: false,
          useQuiescence: useQuiescence,
          deadlineMs: deadlineMs,
          stopwatch: stopwatch,
        );
        game.undo_move();
        if (score > value) value = score;
        if (value > alpha) alpha = value;
        if (alpha >= beta) break;
      }
      return value;
    } else {
      int value = infScore;
      for (final move in moves) {
        game.make_move(move);
        final score = _alphaBeta(
          game,
          depth: depth - 1,
          ply: ply + 1,
          alpha: alpha,
          beta: beta,
          maximizing: true,
          useQuiescence: useQuiescence,
          deadlineMs: deadlineMs,
          stopwatch: stopwatch,
        );
        game.undo_move();
        if (score < value) value = score;
        if (value < beta) beta = value;
        if (alpha >= beta) break;
      }
      return value;
    }
  }

  static int _quiescence(
    ch.Chess game,
    int alpha,
    int beta,
    bool maximizing,
    int remainingDepth,
  ) {
    final standPat = evaluateBoard(game);
    if (remainingDepth <= 0) return standPat;

    if (maximizing) {
      if (standPat >= beta) return beta;
      if (standPat > alpha) alpha = standPat;
    } else {
      if (standPat <= alpha) return alpha;
      if (standPat < beta) beta = standPat;
    }

    final tacticalMoves = _orderMoves(
      game.generate_moves().where((m) => m.captured != null).toList(),
    );

    for (final move in tacticalMoves) {
      game.make_move(move);
      final score = _quiescence(
        game,
        alpha,
        beta,
        !maximizing,
        remainingDepth - 1,
      );
      game.undo_move();
      if (maximizing) {
        if (score >= beta) return beta;
        if (score > alpha) alpha = score;
      } else {
        if (score <= alpha) return alpha;
        if (score < beta) beta = score;
      }
    }
    return maximizing ? alpha : beta;
  }

  static List<ch.Move> _orderMoves(List<ch.Move> moves) {
    moves.sort((a, b) => _moveHeuristic(b).compareTo(_moveHeuristic(a)));
    return moves;
  }

  static int _moveHeuristic(ch.Move m) {
    int score = 0;
    if (m.promotion != null) {
      score += 900 + (_pieceValues[m.promotion!.name] ?? 0);
    }
    if (m.captured != null) {
      final victim = _pieceValues[m.captured!.name] ?? 0;
      final attacker = _pieceValues[m.piece.name] ?? 0;
      score += 1000 + (victim * 10 - attacker); // MVV-LVA
    }
    // Castling bonus in ordering.
    if ((m.flags & ch.Chess.BITS_KSIDE_CASTLE) != 0 ||
        (m.flags & ch.Chess.BITS_QSIDE_CASTLE) != 0) {
      score += 120;
    }
    return score;
  }
}

class _ScoredMove {
  final ch.Move move;
  final String san;
  final int score;

  const _ScoredMove({
    required this.move,
    required this.san,
    required this.score,
  });
}
