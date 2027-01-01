import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chess_models.dart';
import '../services/settings_service.dart';
import '../widgets/chess_board_widget.dart';

class HistoryScreen extends StatelessWidget {
  final SettingsService settingsService;

  const HistoryScreen({super.key, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settingsService,
      builder: (context, _) {
        final games = settingsService.history;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Game History'),
            actions: [
              if (games.isNotEmpty)
                IconButton(
                  tooltip: 'Clear history',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: const Color(0xFF272522),
                        title: const Text('Clear all saved games?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              'Clear',
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) settingsService.clearHistory();
                  },
                ),
            ],
          ),
          body: games.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history, size: 54, color: Colors.white24),
                      SizedBox(height: 12),
                      Text(
                        'No saved games yet',
                        style: TextStyle(fontSize: 16, color: Colors.white60),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Finished games are saved offline automatically.',
                        style: TextStyle(fontSize: 12.5, color: Colors.white38),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: games.length,
                  itemBuilder: (context, index) {
                    final g = games[index];
                    return Card(
                      color: const Color(0xFF272522),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GameReplayScreen(
                              record: g,
                              theme: settingsService.settings.boardTheme,
                            ),
                          ),
                        ),
                        leading: Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            g.result == '1/2-1/2' ? '½-½' : g.result,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: g.result == '1/2-1/2'
                                  ? Colors.amber
                                  : const Color(0xFF81B64C),
                            ),
                          ),
                        ),
                        title: Text(
                          '${g.whiteName} vs ${g.blackName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${g.modeLabel} · ${g.timeControlLabel} · ${g.moveCount} moves\n${g.reason}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                          ),
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          color: const Color(0xFF312E2B),
                          onSelected: (value) {
                            if (value == 'pgn') {
                              Clipboard.setData(ClipboardData(text: g.pgn));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('PGN copied')),
                              );
                            } else if (value == 'delete') {
                              settingsService.deleteGameRecord(g.id);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'pgn',
                              child: Text('Copy PGN'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class GameReplayScreen extends StatefulWidget {
  final GameRecord record;
  final BoardTheme theme;

  const GameReplayScreen({
    super.key,
    required this.record,
    required this.theme,
  });

  @override
  State<GameReplayScreen> createState() => _GameReplayScreenState();
}

class _GameReplayScreenState extends State<GameReplayScreen> {
  final List<ch.Chess> _positions = [];
  final List<String> _sans = [];
  final List<(String?, String?)> _lastMoves = [(null, null)];
  int _ply = 0;
  bool _flip = false;

  @override
  void initState() {
    super.initState();
    final full = ch.Chess();
    if (widget.record.pgn.trim().isNotEmpty) {
      full.load_pgn(widget.record.pgn);
    }
    final moves = full.getHistory({'verbose': true});
    final replay = ch.Chess();
    _positions.add(ch.Chess.fromFEN(replay.fen));

    for (final raw in moves) {
      if (raw is Map) {
        final from = raw['from'] as String?;
        final to = raw['to'] as String?;
        final promo = raw['promotion'] as String?;
        final san = raw['san'] as String? ?? '';
        if (from != null && to != null) {
          replay.move({
            'from': from,
            'to': to,
            if (promo != null) 'promotion': promo,
          });
          _sans.add(san);
          _lastMoves.add((from, to));
          _positions.add(ch.Chess.fromFEN(replay.fen));
        }
      }
    }
    _ply = _positions.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final pos = _positions[_ply];
    final last = _lastMoves[_ply];

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.record.whiteName} vs ${widget.record.blackName}'),
        actions: [
          IconButton(
            tooltip: 'Flip board',
            icon: const Icon(Icons.screen_rotation_alt),
            onPressed: () => setState(() => _flip = !_flip),
          ),
          IconButton(
            tooltip: 'Copy PGN',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: widget.record.pgn));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('PGN copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 44,
              color: const Color(0xFF262421),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                itemCount: _sans.length,
                itemBuilder: (context, i) {
                  final active = _ply == i + 1;
                  final moveNum = (i ~/ 2) + 1;
                  final prefix = i.isEven ? '$moveNum. ' : '';
                  return Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text('$prefix${_sans[i]}'),
                      selected: active,
                      onSelected: (_) => setState(() => _ply = i + 1),
                      selectedColor: const Color(0xFF81B64C),
                      backgroundColor: const Color(0xFF33302C),
                      labelStyle: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  );
                },
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ChessBoardWidget(
                game: pos,
                theme: widget.theme,
                flipBoard: _flip,
                interactive: false,
                lastMoveFrom: last.$1,
                lastMoveTo: last.$2,
                onMove: (from, to, promo) {},
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Result: ${widget.record.result} · ${widget.record.reason}',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
              color: const Color(0xFF262421),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: const Icon(Icons.first_page),
                    onPressed: _ply > 0 ? () => setState(() => _ply = 0) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _ply > 0 ? () => setState(() => _ply--) : null,
                  ),
                  Text(
                    'Move $_ply / ${_positions.length - 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _ply < _positions.length - 1
                        ? () => setState(() => _ply++)
                        : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.last_page),
                    onPressed: _ply < _positions.length - 1
                        ? () => setState(() => _ply = _positions.length - 1)
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
