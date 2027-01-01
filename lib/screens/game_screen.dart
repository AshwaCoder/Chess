import 'dart:async';

import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/bot_engine.dart';
import '../models/chess_models.dart';
import '../services/p2p_service.dart';
import '../services/settings_service.dart';
import '../services/sound_service.dart';
import '../widgets/chess_board_widget.dart';
import '../widgets/chess_pieces.dart';
import '../widgets/eval_bar.dart';

class GameScreen extends StatefulWidget {
  final GameMode mode;
  final SettingsService settingsService;
  final TimeControl timeControl;
  final bool localPlayerIsWhite;
  final String whiteName;
  final String blackName;
  final BotProfile? botProfile;
  final P2PSession? p2pSession;
  final bool? autoFlipOverride;

  const GameScreen({
    super.key,
    required this.mode,
    required this.settingsService,
    required this.timeControl,
    required this.localPlayerIsWhite,
    required this.whiteName,
    required this.blackName,
    this.botProfile,
    this.p2pSession,
    this.autoFlipOverride,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  ch.Chess _game = ch.Chess();

  // Timeline for move-list scrubbing & replay.
  final List<String> _fens = [];
  final List<String> _sans = [];
  final List<(String?, String?)> _moveCoords = [(null, null)];
  int _viewPly = 0;

  // Clocks (milliseconds for smooth increment & sub-10s tenths display).
  late int _whiteMs;
  late int _blackMs;
  Timer? _clockTimer;
  DateTime? _lastTick;
  bool _clockStarted = false;

  // Game state
  bool _manualFlip = false;
  bool _isBotThinking = false;
  bool _gameEnded = false;
  bool _resultDialogShown = false;
  String? _resultCode; // '1-0', '0-1', '1/2-1/2'
  String? _resultReason;
  int _evalCp = 0;
  int _gameEpoch = 0; // Guards against stale bot isolate replies after reset.
  bool _peerConnected = true;

  // P2P subscriptions
  StreamSubscription<P2PMessage>? _p2pMsgSub;
  StreamSubscription<bool>? _p2pConnSub;

  bool get _isP2P =>
      widget.mode == GameMode.p2pHost || widget.mode == GameMode.p2pClient;

  bool get _isVsBot => widget.mode == GameMode.vsBot;

  bool get _isLivePly => _viewPly == _fens.length - 1;

  bool get _autoFlip =>
      widget.mode == GameMode.passAndPlay &&
      (widget.autoFlipOverride ??
          widget.settingsService.settings.autoFlipPassAndPlay);

  bool get _shouldFlip {
    if (_autoFlip) {
      return _displayedGame.turn == ch.Color.BLACK;
    }
    final base = !widget.localPlayerIsWhite;
    return _manualFlip ? !base : base;
  }

  ch.Chess get _displayedGame =>
      _isLivePly ? _game : ch.Chess.fromFEN(_fens[_viewPly]);

  @override
  void initState() {
    super.initState();
    _initNewGameState();
    _attachP2PListeners();
  }

  void _initNewGameState() {
    _gameEpoch++;
    _game = ch.Chess();
    _fens
      ..clear()
      ..add(_game.fen);
    _sans.clear();
    _moveCoords
      ..clear()
      ..add((null, null));
    _viewPly = 0;

    _whiteMs = widget.timeControl.initialSeconds * 1000;
    _blackMs = widget.timeControl.initialSeconds * 1000;
    _clockTimer?.cancel();
    _clockTimer = null;
    _clockStarted = false;
    _lastTick = null;

    _isBotThinking = false;
    _gameEnded = false;
    _resultDialogShown = false;
    _resultCode = null;
    _resultReason = null;
    _evalCp = 0;

    _scheduleBotMoveIfNeeded();
    _refreshEvalIfNeeded();
  }

  void _attachP2PListeners() {
    if (!_isP2P || widget.p2pSession == null) return;
    _peerConnected = widget.p2pSession!.isConnected;

    _p2pConnSub = widget.p2pSession!.connectionChanges.listen((connected) {
      if (!mounted) return;
      setState(() => _peerConnected = connected);
      if (!connected && !_gameEnded) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Opponent disconnected from local P2P room.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    });

    _p2pMsgSub = widget.p2pSession!.messages.listen((msg) {
      if (!mounted) return;
      switch (msg.type) {
        case 'move':
          final from = msg.data['from'] as String?;
          final to = msg.data['to'] as String?;
          final promo = msg.data['promotion'] as String?;
          if (from != null && to != null) {
            final applied = _applyMove(
              from,
              to,
              promo,
              broadcastP2P: false,
              overrideWhiteMs: (msg.data['whiteMs'] as num?)?.toInt(),
              overrideBlackMs: (msg.data['blackMs'] as num?)?.toInt(),
            );
            if (!applied) {
              debugPrint('Rejected invalid P2P move: $from->$to');
            }
          }
          break;
        case 'resign':
          final winnerIsWhite =
              msg.data['winnerIsWhite'] as bool? ?? widget.localPlayerIsWhite;
          _finishGame(winnerIsWhite ? '1-0' : '0-1', 'Opponent resigned');
          break;
        case 'timeout':
          final winnerIsWhite =
              msg.data['winnerIsWhite'] as bool? ?? widget.localPlayerIsWhite;
          _finishGame(
            winnerIsWhite ? '1-0' : '0-1',
            'Opponent ran out of time',
          );
          break;
        case 'draw_offer':
          _showIncomingDrawOffer();
          break;
        case 'draw_accept':
          _finishGame('1/2-1/2', 'Draw by agreement');
          break;
        case 'draw_decline':
          _showToast('Opponent declined draw offer.');
          break;
        case 'undo_request':
          _showIncomingUndoRequest();
          break;
        case 'undo_accept':
          _popHalfMoves(1);
          _showToast('Takeback accepted.');
          break;
        case 'undo_decline':
          _showToast('Opponent declined takeback.');
          break;
        case 'rematch_request':
          _showIncomingRematchOffer();
          break;
        case 'rematch_accept':
          setState(() => _initNewGameState());
          _showToast('Rematch started!');
          break;
        case 'chat_quick':
          final text = msg.data['text'] as String?;
          if (text != null && text.isNotEmpty) {
            SoundService.instance.play(ChessSound.notify);
            _showToast('${_opponentName()}: "$text"');
          }
          break;
      }
    });
  }

  String _opponentName() =>
      widget.localPlayerIsWhite ? widget.blackName : widget.whiteName;

  void _ensureClockRunning() {
    if (widget.timeControl.isUnlimited || _clockStarted || _gameEnded) return;
    _clockStarted = true;
    _lastTick = DateTime.now();
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || _gameEnded) {
        _clockTimer?.cancel();
        return;
      }
      final now = DateTime.now();
      final elapsed = now.difference(_lastTick ?? now).inMilliseconds;
      _lastTick = now;

      setState(() {
        if (_game.turn == ch.Color.WHITE) {
          _whiteMs = (_whiteMs - elapsed).clamp(0, 99999999);
          if (_whiteMs == 0) {
            _finishGame('0-1', 'White flagged on time');
            if (_isP2P && widget.localPlayerIsWhite) {
              widget.p2pSession?.send('timeout', {'winnerIsWhite': false});
            }
          }
        } else {
          _blackMs = (_blackMs - elapsed).clamp(0, 99999999);
          if (_blackMs == 0) {
            _finishGame('1-0', 'Black flagged on time');
            if (_isP2P && !widget.localPlayerIsWhite) {
              widget.p2pSession?.send('timeout', {'winnerIsWhite': true});
            }
          }
        }
      });
    });
  }

  bool _applyMove(
    String from,
    String to,
    String? promotion, {
    bool broadcastP2P = true,
    int? overrideWhiteMs,
    int? overrideBlackMs,
  }) {
    if (_gameEnded) return false;
    final moverWasWhite = _game.turn == ch.Color.WHITE;

    final map = <String, dynamic>{'from': from, 'to': to};
    if (promotion != null && promotion.isNotEmpty) {
      map['promotion'] = promotion;
    }

    // Match verbose move metadata for accurate sound & SAN.
    final legal = _game.generate_moves({'square': from});
    ch.Move? matched;
    for (final m in legal) {
      if (m.toAlgebraic == to) {
        if (promotion == null ||
            m.promotion == null ||
            m.promotion!.name == promotion) {
          matched = m;
          break;
        }
      }
    }
    if (matched == null) return false;

    final san = _game.move_to_san(matched);
    final ok = _game.move(map);
    if (!ok) return false;

    // Apply time increment after move (only after clock started or starting now).
    final incMs = widget.timeControl.incrementSeconds * 1000;
    if (!widget.timeControl.isUnlimited) {
      if (overrideWhiteMs != null) {
        _whiteMs = overrideWhiteMs;
      } else if (moverWasWhite && _clockStarted) {
        _whiteMs += incMs;
      }
      if (overrideBlackMs != null) {
        _blackMs = overrideBlackMs;
      } else if (!moverWasWhite && _clockStarted) {
        _blackMs += incMs;
      }
      _ensureClockRunning();
    }

    setState(() {
      _fens.add(_game.fen);
      _sans.add(san);
      _moveCoords.add((from, to));
      _viewPly = _fens.length - 1;
    });

    if (broadcastP2P && _isP2P) {
      widget.p2pSession?.send('move', {
        'from': from,
        'to': to,
        if (promotion != null) 'promotion': promotion,
        'whiteMs': _whiteMs,
        'blackMs': _blackMs,
      });
    }

    // Play Chess.com-style contextual sound (_finishGame plays gameEnd).
    if (!_game.in_checkmate && !_game.in_draw && !_game.in_stalemate) {
      if (_game.in_check) {
        SoundService.instance.play(ChessSound.check);
      } else if (matched.promotion != null) {
        SoundService.instance.play(ChessSound.promote);
      } else if ((matched.flags & ch.Chess.BITS_KSIDE_CASTLE) != 0 ||
          (matched.flags & ch.Chess.BITS_QSIDE_CASTLE) != 0) {
        SoundService.instance.play(ChessSound.castle);
      } else if (matched.captured != null) {
        SoundService.instance.play(ChessSound.capture);
      } else {
        SoundService.instance.play(ChessSound.move);
      }
    }

    _checkNaturalGameOver();
    if (!_gameEnded) {
      _refreshEvalIfNeeded();
      _scheduleBotMoveIfNeeded();
    }
    return true;
  }

  void _checkNaturalGameOver() {
    if (_game.in_checkmate) {
      final whiteWon = _game.turn == ch.Color.BLACK;
      _finishGame(whiteWon ? '1-0' : '0-1', 'Checkmate');
    } else if (_game.in_stalemate) {
      _finishGame('1/2-1/2', 'Stalemate');
    } else if (_game.insufficient_material) {
      _finishGame('1/2-1/2', 'Draw · Insufficient material');
    } else if (_game.in_threefold_repetition) {
      _finishGame('1/2-1/2', 'Draw · Threefold repetition');
    } else if (_game.in_draw) {
      _finishGame('1/2-1/2', 'Draw · 50-move rule');
    }
  }

  void _finishGame(String result, String reason) {
    if (_gameEnded) return;
    _clockTimer?.cancel();
    _gameEnded = true;
    _resultCode = result;
    _resultReason = reason;
    _isBotThinking = false;
    SoundService.instance.play(ChessSound.gameEnd);

    // Build clean PGN with headers.
    _game.set_header(['Event', _modeLabel()]);
    _game.set_header(['Date', _dateString(DateTime.now())]);
    _game.set_header(['White', widget.whiteName]);
    _game.set_header(['Black', widget.blackName]);
    _game.set_header(['Result', result]);

    final record = GameRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      whiteName: widget.whiteName,
      blackName: widget.blackName,
      modeLabel: _modeLabel(),
      result: result,
      reason: reason,
      timeControlLabel: widget.timeControl.label,
      pgn: _game.pgn(),
      moveCount: (_sans.length + 1) ~/ 2,
      playedAt: DateTime.now(),
    );
    if (_sans.isNotEmpty) {
      widget.settingsService.saveGameRecord(record);
    }

    if (mounted) {
      setState(() {});
      if (!_resultDialogShown) {
        _resultDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showResultDialog(result, reason);
        });
      }
    }
  }

  Future<void> _scheduleBotMoveIfNeeded() async {
    if (!_isVsBot || _gameEnded || _isBotThinking) return;
    final bot = widget.botProfile ?? BotProfile.presets[2];
    final botIsWhite = !widget.localPlayerIsWhite;
    final isBotTurn = (_game.turn == ch.Color.WHITE) == botIsWhite;
    if (!isBotTurn) return;

    final epoch = _gameEpoch;
    final fen = _game.fen;
    setState(() => _isBotThinking = true);

    // Small natural pause so human sees their move land before bot responds.
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || epoch != _gameEpoch || _gameEnded) return;

    final move = await BotEngine.getBestMoveAsync(
      fen: fen,
      depth: bot.depth,
      maxThinkMs: bot.maxThinkMs,
      blunderChance: bot.blunderChance,
      topMovePool: bot.topMovePool,
      maxPoolLossCp: bot.maxPoolLossCp,
      evalNoiseCp: bot.evalNoiseCp,
      temperature: bot.temperature,
      styleName: bot.style.name,
      useOpeningBook: bot.useOpeningBook,
      useQuiescence: bot.useQuiescence,
    );

    if (!mounted || epoch != _gameEpoch || _gameEnded) return;
    setState(() => _isBotThinking = false);

    if (move != null) {
      _applyMove(move.from, move.to, move.promotion, broadcastP2P: false);
    }
  }

  Future<void> _refreshEvalIfNeeded() async {
    if (_isP2P || !widget.settingsService.settings.showEvalBar || _gameEnded) {
      return;
    }
    final epoch = _gameEpoch;
    final fen = _game.fen;
    final score = await BotEngine.evaluatePositionAsync(fen, depth: 2);
    if (!mounted || epoch != _gameEpoch) return;
    setState(() => _evalCp = score);
  }

  void _popHalfMoves(int count) {
    if (_gameEnded || _sans.isEmpty) return;
    _gameEpoch++;
    _isBotThinking = false;
    var removed = 0;
    while (removed < count && _sans.isNotEmpty) {
      final undone = _game.undo_move();
      if (undone == null) break;
      _sans.removeLast();
      _fens.removeLast();
      _moveCoords.removeLast();
      removed++;
    }
    setState(() {
      _viewPly = _fens.length - 1;
    });
    _refreshEvalIfNeeded();
  }

  void _handleUndoButton() {
    if (_gameEnded || _sans.isEmpty) return;
    if (_isP2P) {
      widget.p2pSession?.send('undo_request');
      _showToast('Takeback request sent.');
      return;
    }
    if (_isVsBot) {
      final count =
          _sans.length >= 2 &&
              ((_game.turn == ch.Color.WHITE) == widget.localPlayerIsWhite)
          ? 2
          : 1;
      _popHalfMoves(count);
    } else {
      _popHalfMoves(1);
    }
  }

  void _handleResignButton() {
    if (_gameEnded) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        title: const Text('Resign Game?'),
        content: const Text('Are you sure you want to resign this match?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              final resigningWhite = _isP2P || _isVsBot
                  ? widget.localPlayerIsWhite
                  : _game.turn == ch.Color.WHITE;
              if (_isP2P) {
                widget.p2pSession?.send('resign', {
                  'winnerIsWhite': !resigningWhite,
                });
              }
              _finishGame(
                resigningWhite ? '0-1' : '1-0',
                '${resigningWhite ? "White" : "Black"} resigned',
              );
            },
            child: const Text(
              'Resign',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  void _handleDrawButton() {
    if (_gameEnded) return;
    if (_isP2P) {
      widget.p2pSession?.send('draw_offer');
      _showToast('Draw offer sent.');
    } else if (_isVsBot) {
      // Bot accepts draw only if it is losing or completely equal late in game.
      final botIsWhite = !widget.localPlayerIsWhite;
      final botAdvantage = botIsWhite ? _evalCp : -_evalCp;
      if (botAdvantage <= -80 && _sans.length >= 16) {
        _finishGame(
          '1/2-1/2',
          'Draw accepted by ${widget.botProfile?.name ?? "Bot"}',
        );
      } else {
        _showToast(
          '${widget.botProfile?.name ?? "Bot"} declined your draw offer.',
        );
      }
    } else {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF272522),
          title: const Text('Agree to a Draw?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep Playing'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _finishGame('1/2-1/2', 'Draw by agreement');
              },
              child: const Text(
                'Accept Draw',
                style: TextStyle(color: Color(0xFF81B64C)),
              ),
            ),
          ],
        ),
      );
    }
  }

  void _handleRematch() {
    if (_isP2P) {
      widget.p2pSession?.send('rematch_request');
      _showToast('Rematch request sent to opponent.');
      return;
    }
    setState(() => _initNewGameState());
  }

  void _showIncomingDrawOffer() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        title: const Text('Draw Offer'),
        content: Text('${_opponentName()} offers a draw. Accept?'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.p2pSession?.send('draw_decline');
            },
            child: const Text('Decline'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.p2pSession?.send('draw_accept');
              _finishGame('1/2-1/2', 'Draw by agreement');
            },
            child: const Text(
              'Accept',
              style: TextStyle(color: Color(0xFF81B64C)),
            ),
          ),
        ],
      ),
    );
  }

  void _showIncomingUndoRequest() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        title: const Text('Takeback Request'),
        content: Text('${_opponentName()} wants to take back the last move.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.p2pSession?.send('undo_decline');
            },
            child: const Text('Decline'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.p2pSession?.send('undo_accept');
              _popHalfMoves(1);
            },
            child: const Text(
              'Allow',
              style: TextStyle(color: Color(0xFF81B64C)),
            ),
          ),
        ],
      ),
    );
  }

  void _showIncomingRematchOffer() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        title: const Text('Rematch?'),
        content: Text('${_opponentName()} wants to play again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.p2pSession?.send('rematch_accept');
              setState(() => _initNewGameState());
            },
            child: const Text(
              'Play Again',
              style: TextStyle(color: Color(0xFF81B64C)),
            ),
          ),
        ],
      ),
    );
  }

  void _showResultDialog(String result, String reason) {
    final title = switch (result) {
      '1-0' => '${widget.whiteName} Wins!',
      '0-1' => '${widget.blackName} Wins!',
      _ => 'Game Drawn',
    };

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF272522),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          children: [
            Icon(
              result == '1/2-1/2' ? Icons.handshake : Icons.emoji_events,
              size: 46,
              color: result == '1/2-1/2'
                  ? Colors.amber
                  : const Color(0xFF81B64C),
            ),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center),
          ],
        ),
        content: Text(
          '$reason\nScore: $result · ${(_sans.length + 1) ~/ 2} moves',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF81B64C),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _handleRematch();
                },
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Rematch'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _game.pgn()));
                  _showToast('PGN copied to clipboard');
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy PGN'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Review Board'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                child: const Text(
                  'Home',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showQuickEmoteSheet() {
    const phrases = ['GLHF!', 'Nice move!', 'Interesting!', 'Oops!', 'GG!'];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF272522),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: phrases.map((p) {
              return ActionChip(
                label: Text(p),
                backgroundColor: const Color(0xFF383531),
                onPressed: () {
                  widget.p2pSession?.send('chat_quick', {'text': p});
                  Navigator.pop(ctx);
                  _showToast('Sent: "$p"');
                },
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  void _showToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  String _modeLabel() => switch (widget.mode) {
    GameMode.vsBot => 'vs ${widget.botProfile?.name ?? "Bot"}',
    GameMode.passAndPlay => 'Pass & Play',
    GameMode.p2pHost => 'Offline P2P',
    GameMode.p2pClient => 'Offline P2P',
  };

  String _dateString(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  String _formatClock(int ms) {
    if (widget.timeControl.isUnlimited) return '∞';
    final clamped = ms < 0 ? 0 : ms;
    final totalSec = clamped ~/ 1000;
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    if (totalSec < 10) {
      final tenths = (clamped % 1000) ~/ 100;
      return '$m:$s.$tenths';
    }
    return '$m:$s';
  }

  // Compute captured pieces + material difference from current displayed board.
  (List<String> whiteCaptured, List<String> blackCaptured, int matDiff)
  _computeCaptures(ch.Chess board) {
    const startCounts = {'p': 8, 'n': 2, 'b': 2, 'r': 2, 'q': 1};
    const vals = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9};
    const order = ['q', 'r', 'b', 'n', 'p'];

    final wLeft = {'p': 0, 'n': 0, 'b': 0, 'r': 0, 'q': 0};
    final bLeft = {'p': 0, 'n': 0, 'b': 0, 'r': 0, 'q': 0};

    for (int r = 0; r < 8; r++) {
      for (int f = 0; f < 8; f++) {
        final p = board.board[(r << 4) | f];
        if (p == null || p.type.name == 'k') continue;
        if (p.color == ch.Color.WHITE) {
          wLeft[p.type.name] = (wLeft[p.type.name] ?? 0) + 1;
        } else {
          bLeft[p.type.name] = (bLeft[p.type.name] ?? 0) + 1;
        }
      }
    }

    final whiteCaptured = <String>[];
    final blackCaptured = <String>[];
    int whiteMat = 0;
    int blackMat = 0;

    for (final t in order) {
      final wMissing = (startCounts[t]! - (wLeft[t] ?? 0)).clamp(0, 8);
      final bMissing = (startCounts[t]! - (bLeft[t] ?? 0)).clamp(0, 8);
      for (int i = 0; i < bMissing; i++) {
        whiteCaptured.add('b$t');
      }
      for (int i = 0; i < wMissing; i++) {
        blackCaptured.add('w$t');
      }
      whiteMat += (wLeft[t] ?? 0) * vals[t]!;
      blackMat += (bLeft[t] ?? 0) * vals[t]!;
    }

    return (whiteCaptured, blackCaptured, whiteMat - blackMat);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _p2pMsgSub?.cancel();
    _p2pConnSub?.cancel();
    if (_isP2P) {
      widget.p2pSession?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsService,
      builder: (context, _) {
        final settings = widget.settingsService.settings;
        final displayed = _displayedGame;
        final flipped = _shouldFlip;
        final (whiteCaps, blackCaps, matDiff) = _computeCaptures(displayed);
        final lastCoord = _moveCoords[_viewPly];

        final showEval = !_isP2P && settings.showEvalBar;
        final isWhiteTurn = _game.turn == ch.Color.WHITE;

        final allowedColor = (_isP2P || _isVsBot)
            ? (widget.localPlayerIsWhite ? ch.Color.WHITE : ch.Color.BLACK)
            : null;
        final canMoveNow =
            !_gameEnded &&
            _isLivePly &&
            !_isBotThinking &&
            (!_isP2P || _peerConnected);

        // Determine top vs bottom player headers according to visual flip.
        final topIsWhite = flipped;
        final bottomIsWhite = !flipped;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _modeLabel(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _gameEnded
                      ? '${_resultCode ?? ''} · ${_resultReason ?? ''}'
                      : (_isP2P
                            ? (_peerConnected
                                  ? 'Connected · Offline LAN'
                                  : 'Disconnected')
                            : (_isBotThinking
                                  ? 'Thinking...'
                                  : '${widget.timeControl.label} · ${isWhiteTurn ? 'White' : 'Black'} to move')),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _isP2P && !_peerConnected
                        ? Colors.redAccent
                        : Colors.white60,
                  ),
                ),
              ],
            ),
            actions: [
              if (_isP2P)
                IconButton(
                  tooltip: 'Quick chat',
                  icon: const Icon(Icons.chat_bubble_outline),
                  onPressed: _showQuickEmoteSheet,
                ),
              IconButton(
                tooltip: 'Flip board',
                icon: const Icon(Icons.screen_rotation_alt),
                onPressed: () => setState(() => _manualFlip = !_manualFlip),
              ),
              IconButton(
                tooltip: 'New / Rematch',
                icon: const Icon(Icons.refresh),
                onPressed: _handleRematch,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Scrollable SAN move history strip (tap to scrub/review!).
                _buildMoveRibbon(),

                const Spacer(flex: 1),

                // Top player header
                _buildPlayerHeader(
                  name: topIsWhite ? widget.whiteName : widget.blackName,
                  subtitle: _playerSubtitle(topIsWhite),
                  clockMs: topIsWhite ? _whiteMs : _blackMs,
                  isActive: !_gameEnded && isWhiteTurn == topIsWhite,
                  isWhite: topIsWhite,
                  capturedPieces: topIsWhite ? whiteCaps : blackCaps,
                  matAdv: topIsWhite ? matDiff : -matDiff,
                  isBot: _isVsBot && (topIsWhite != widget.localPlayerIsWhite),
                ),

                // Board + optional Eval Bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final evalWidth = showEval ? 28.0 : 0.0;
                      final boardSide = (constraints.maxWidth - evalWidth)
                          .clamp(220.0, 560.0);
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (showEval) ...[
                            EvalBar(
                              evalCp: _evalCp,
                              flipBoard: flipped,
                              height: boardSide,
                            ),
                            const SizedBox(width: 6),
                          ],
                          SizedBox(
                            width: boardSide,
                            height: boardSide,
                            child: ChessBoardWidget(
                              game: displayed,
                              theme: settings.boardTheme,
                              flipBoard: flipped,
                              interactive: canMoveNow,
                              allowedColor: allowedColor,
                              showLegalMoves: settings.showLegalMoves,
                              showCoordinates: settings.showCoordinates,
                              lastMoveFrom: lastCoord.$1,
                              lastMoveTo: lastCoord.$2,
                              onMove: (from, to, promo) {
                                _applyMove(from, to, promo);
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // Bottom player header
                _buildPlayerHeader(
                  name: bottomIsWhite ? widget.whiteName : widget.blackName,
                  subtitle: _playerSubtitle(bottomIsWhite),
                  clockMs: bottomIsWhite ? _whiteMs : _blackMs,
                  isActive: !_gameEnded && isWhiteTurn == bottomIsWhite,
                  isWhite: bottomIsWhite,
                  capturedPieces: bottomIsWhite ? whiteCaps : blackCaps,
                  matAdv: bottomIsWhite ? matDiff : -matDiff,
                  isBot:
                      _isVsBot && (bottomIsWhite != widget.localPlayerIsWhite),
                ),

                if (!_isLivePly)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: InkWell(
                      onTap: () => setState(() => _viewPly = _fens.length - 1),
                      child: const Text(
                        'Viewing past move · Tap to return to live',
                        style: TextStyle(fontSize: 12, color: Colors.amber),
                      ),
                    ),
                  ),

                const Spacer(flex: 1),

                // Bottom Chess.com-style action bar
                _buildActionBar(),
              ],
            ),
          ),
        );
      },
    );
  }

  String? _playerSubtitle(bool isWhite) {
    if (_isVsBot && isWhite != widget.localPlayerIsWhite) {
      return 'Bot · ${widget.botProfile?.rating ?? 1200}';
    }
    return isWhite ? 'White' : 'Black';
  }

  Widget _buildMoveRibbon() {
    if (_sans.isEmpty) {
      return Container(
        height: 36,
        width: double.infinity,
        color: const Color(0xFF262421),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: const Text(
          'Make a move to begin',
          style: TextStyle(fontSize: 12, color: Colors.white38),
        ),
      );
    }

    return Container(
      height: 40,
      color: const Color(0xFF262421),
      child: Row(
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34),
            icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: _viewPly > 0 ? () => setState(() => _viewPly--) : null,
          ),
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _sans.length,
              itemBuilder: (context, i) {
                final moveNum = (i ~/ 2) + 1;
                final active = _viewPly == i + 1;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => setState(() => _viewPly = i + 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF81B64C)
                            : const Color(0xFF33302C),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        i.isEven ? '$moveNum. ${_sans[i]}' : _sans[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: active
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34),
            icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: _viewPly < _fens.length - 1
                ? () => setState(() => _viewPly++)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerHeader({
    required String name,
    required String? subtitle,
    required int clockMs,
    required bool isActive,
    required bool isWhite,
    required List<String> capturedPieces,
    required int matAdv,
    required bool isBot,
  }) {
    final isLowTime = !widget.timeControl.isUnlimited && clockMs < 20000;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFF383531) : const Color(0xFF272522),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? const Color(0xFF81B64C) : Colors.white10,
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isBot
                  ? (widget.botProfile?.accentColor.withValues(alpha: 0.25) ??
                        Colors.white12)
                  : (isWhite
                        ? const Color(0xFFEEEED2)
                        : const Color(0xFF1F1D1B)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(
              isBot
                  ? (widget.botProfile?.icon ?? Icons.smart_toy)
                  : Icons.person,
              size: 20,
              color: isBot
                  ? (widget.botProfile?.accentColor ?? Colors.white)
                  : (isWhite ? Colors.black87 : Colors.white70),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 18,
                  child: Row(
                    children: [
                      Flexible(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: capturedPieces
                              .map(
                                (pk) => Padding(
                                  padding: const EdgeInsets.only(right: 1),
                                  child: ChessPieceWidget(
                                    pieceKey: pk,
                                    size: 15,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      if (matAdv > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            '+$matAdv',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isActive
                  ? (isLowTime ? const Color(0xFFB32D2E) : Colors.white)
                  : Colors.black38,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _formatClock(clockMs),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                fontFamily: 'monospace',
                color: isActive
                    ? (isLowTime ? Colors.white : const Color(0xFF1F1D1B))
                    : Colors.white54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF262421),
        border: Border(top: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _actionBtn(
            icon: Icons.undo_rounded,
            label: 'Undo',
            onTap: !_gameEnded && _sans.isNotEmpty ? _handleUndoButton : null,
          ),
          _actionBtn(
            icon: Icons.handshake_outlined,
            label: 'Draw',
            onTap: !_gameEnded ? _handleDrawButton : null,
          ),
          _actionBtn(
            icon: Icons.flag_outlined,
            label: 'Resign',
            onTap: !_gameEnded ? _handleResignButton : null,
          ),
          _actionBtn(
            icon: Icons.screen_rotation_alt,
            label: 'Flip',
            onTap: () => setState(() => _manualFlip = !_manualFlip),
          ),
          _actionBtn(
            icon: Icons.replay_rounded,
            label: 'New',
            onTap: _handleRematch,
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    final color = onTap == null ? Colors.white24 : Colors.white70;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}
