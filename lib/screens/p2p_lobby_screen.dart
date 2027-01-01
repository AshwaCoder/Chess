import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/chess_models.dart';
import '../services/p2p_service.dart';
import '../services/settings_service.dart';
import '../services/sound_service.dart';
import 'game_screen.dart';

class P2PLobbyScreen extends StatefulWidget {
  final SettingsService settingsService;

  const P2PLobbyScreen({super.key, required this.settingsService});

  @override
  State<P2PLobbyScreen> createState() => _P2PLobbyScreenState();
}

class _P2PLobbyScreenState extends State<P2PLobbyScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final P2PSession _hostSession = P2PSession();
  final P2PSession _joinSession = P2PSession();

  // Host state
  TimeControl _hostTime = TimeControl.presets[5]; // 10 min
  PlayerSide _hostSide = PlayerSide.white;
  bool _isHosting = false;
  String? _hostError;
  StreamSubscription<P2PMessage>? _hostMsgSub;

  // Join state
  final _ipCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '$kDefaultP2PPort');
  final _codeCtrl = TextEditingController();
  bool _isJoining = false;
  String? _joinError;
  List<DiscoveredGame> _nearbyGames = [];
  StreamSubscription<List<DiscoveredGame>>? _discoverySub;

  bool _handedOffToGame = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _discoverySub = _joinSession.discoveredGames.listen((games) {
      if (mounted) setState(() => _nearbyGames = games);
    });
    _tabs.addListener(() {
      if (_tabs.index == 1 && !_isHosting) {
        _joinSession.startDiscovery();
      } else {
        _joinSession.stopDiscovery();
      }
    });
  }

  @override
  void dispose() {
    _hostMsgSub?.cancel();
    _discoverySub?.cancel();
    _tabs.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _codeCtrl.dispose();
    if (!_handedOffToGame) {
      _hostSession.dispose();
      _joinSession.dispose();
    }
    super.dispose();
  }

  Future<void> _startHosting() async {
    setState(() {
      _hostError = null;
      _isHosting = true;
    });
    final hostColor = switch (_hostSide) {
      PlayerSide.white => 'white',
      PlayerSide.black => 'black',
      PlayerSide.random => Random().nextBool() ? 'white' : 'black',
    };

    try {
      await _hostSession.startHost(
        hostName: widget.settingsService.settings.playerName,
        timeControl: _hostTime,
        hostColor: hostColor,
      );
      _hostMsgSub?.cancel();
      _hostMsgSub = _hostSession.messages.listen((msg) {
        if (msg.type == 'join' && _hostSession.isConnected && mounted) {
          SoundService.instance.play(ChessSound.notify);
          final guestName = msg.data['name'] as String? ?? 'Opponent';
          final hostIsWhite = hostColor == 'white';
          _handedOffToGame = true;
          _joinSession.dispose();
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => GameScreen(
                mode: GameMode.p2pHost,
                settingsService: widget.settingsService,
                p2pSession: _hostSession,
                timeControl: _hostTime,
                localPlayerIsWhite: hostIsWhite,
                whiteName: hostIsWhite
                    ? widget.settingsService.settings.playerName
                    : guestName,
                blackName: hostIsWhite
                    ? guestName
                    : widget.settingsService.settings.playerName,
              ),
            ),
          );
        }
      });
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() {
          _isHosting = false;
          _hostError = 'Could not start server: $e';
        });
      }
    }
  }

  Future<void> _stopHosting() async {
    _hostMsgSub?.cancel();
    await _hostSession.close();
    if (mounted) setState(() => _isHosting = false);
  }

  Future<void> _joinGame({
    required String ip,
    required int port,
    required String code,
  }) async {
    setState(() {
      _isJoining = true;
      _joinError = null;
    });
    try {
      final startMsg = await _joinSession.joinHost(
        ip: ip,
        port: port,
        code: code,
        guestName: widget.settingsService.settings.playerName,
      );
      SoundService.instance.play(ChessSound.notify);
      final tcMap = startMsg.data['timeControl'] as Map<String, dynamic>?;
      final tc = tcMap != null
          ? TimeControl.fromJson(tcMap)
          : TimeControl.presets[5];
      final guestIsWhite = startMsg.data['guestColor'] == 'white';
      final hostName = startMsg.data['hostName'] as String? ?? 'Host';
      final guestName = widget.settingsService.settings.playerName;

      if (!mounted) return;
      _handedOffToGame = true;
      _hostSession.dispose();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => GameScreen(
            mode: GameMode.p2pClient,
            settingsService: widget.settingsService,
            p2pSession: _joinSession,
            timeControl: tc,
            localPlayerIsWhite: guestIsWhite,
            whiteName: guestIsWhite ? guestName : hostName,
            blackName: guestIsWhite ? hostName : guestName,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isJoining = false;
          _joinError =
              'Connection failed: ${e.toString().replaceFirst('Exception: ', '')}';
        });
        _joinSession.startDiscovery();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline P2P (Wi-Fi / Hotspot)'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: const Color(0xFF81B64C),
          labelColor: const Color(0xFF81B64C),
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.wifi_tethering), text: 'Host Room'),
            Tab(icon: Icon(Icons.wifi_find), text: 'Join Room'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [_buildHostTab(), _buildJoinTab()],
      ),
    );
  }

  Widget _buildHostTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF272522),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, color: Color(0xFF81B64C)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No internet required! Turn on one phone\'s Hotspot (or join the same Wi-Fi), then host here.',
                  style: TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!_isHosting) ...[
          const Text(
            'Your Color',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<PlayerSide>(
            segments: const [
              ButtonSegment(value: PlayerSide.white, label: Text('White')),
              ButtonSegment(value: PlayerSide.random, label: Text('Random')),
              ButtonSegment(value: PlayerSide.black, label: Text('Black')),
            ],
            selected: {_hostSide},
            onSelectionChanged: (s) => setState(() => _hostSide = s.first),
          ),
          const SizedBox(height: 16),
          const Text(
            'Time Control',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TimeControl.presets.map((tc) {
              final selected = tc.id == _hostTime.id;
              return ChoiceChip(
                label: Text(tc.label),
                selected: selected,
                onSelected: (_) => setState(() => _hostTime = tc),
                selectedColor: const Color(0xFF81B64C),
                backgroundColor: const Color(0xFF302E2B),
              );
            }).toList(),
          ),
          if (_hostError != null) ...[
            const SizedBox(height: 12),
            Text(_hostError!, style: const TextStyle(color: Colors.redAccent)),
          ],
          const SizedBox(height: 22),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF81B64C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _startHosting,
              icon: const Icon(Icons.wifi_tethering),
              label: const Text(
                'Start Hosting Game',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF272522),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF81B64C), width: 1.5),
            ),
            child: Column(
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF81B64C),
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Waiting for opponent to join...',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: QrImageView(
                    data: _hostSession.qrPayload,
                    size: 170,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Room Code',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                Text(
                  _hostSession.joinCode,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    color: Color(0xFF81B64C),
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  '${_hostSession.hostIp}:${_hostSession.port}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        final txt =
                            'IP: ${_hostSession.hostIp}\nPort: ${_hostSession.port}\nCode: ${_hostSession.joinCode}';
                        Clipboard.setData(ClipboardData(text: txt));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Room details copied')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy Info'),
                    ),
                    TextButton.icon(
                      onPressed: _stopHosting,
                      icon: const Icon(Icons.close, color: Colors.redAccent),
                      label: const Text(
                        'Cancel',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildJoinTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Text(
              'Nearby Hosted Games',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _joinSession.startDiscovery(),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Scan'),
            ),
          ],
        ),
        if (_nearbyGames.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF272522),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Scanning same Wi-Fi/Hotspot...\nIf no room appears, enter the host\'s IP & 4-digit code below.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 12.5),
            ),
          )
        else
          ..._nearbyGames.map(
            (g) => Card(
              color: const Color(0xFF272522),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF3E5929),
                  child: Icon(Icons.person, color: Colors.white),
                ),
                title: Text(
                  '${g.hostName}\'s Game',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${g.timeControlLabel} · ${g.ip}:${g.port}'),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF81B64C),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isJoining
                      ? null
                      : () => _joinGame(ip: g.ip, port: g.port, code: g.code),
                  child: const Text('Join'),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        const Divider(color: Colors.white12),
        const SizedBox(height: 12),
        const Text(
          'Manual Join (Direct IP)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _ipCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Host IP',
                  hintText: '192.168.43.1',
                  filled: true,
                  fillColor: const Color(0xFF272522),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 1,
              child: TextField(
                controller: _portCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Port',
                  filled: true,
                  fillColor: const Color(0xFF272522),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _codeCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: InputDecoration(
            labelText: '4-Digit Room Code',
            hintText: 'e.g. 4821',
            counterText: '',
            filled: true,
            fillColor: const Color(0xFF272522),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        if (_joinError != null) ...[
          const SizedBox(height: 10),
          Text(_joinError!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF81B64C),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isJoining
                ? null
                : () {
                    final ip = _ipCtrl.text.trim();
                    final port =
                        int.tryParse(_portCtrl.text.trim()) ?? kDefaultP2PPort;
                    final code = _codeCtrl.text.trim();
                    if (ip.isEmpty || code.length != 4) {
                      setState(() {
                        _joinError =
                            'Enter a valid host IP and 4-digit room code.';
                      });
                      return;
                    }
                    _joinGame(ip: ip, port: port, code: code);
                  },
            icon: _isJoining
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.login_rounded),
            label: Text(
              _isJoining ? 'Connecting...' : 'Join Game',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
