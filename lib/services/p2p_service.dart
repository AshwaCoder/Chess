import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/chess_models.dart';

const int kDefaultP2PPort = 47470;
const int kDiscoveryPort = 47471;

class DiscoveredGame {
  final String ip;
  final int port;
  final String code;
  final String hostName;
  final String timeControlLabel;
  final DateTime lastSeen;

  const DiscoveredGame({
    required this.ip,
    required this.port,
    required this.code,
    required this.hostName,
    required this.timeControlLabel,
    required this.lastSeen,
  });

  String get id => '$ip:$port:$code';
}

class P2PMessage {
  final String type;
  final Map<String, dynamic> data;

  const P2PMessage(this.type, [this.data = const {}]);

  String encode() => jsonEncode({'type': type, ...data});

  static P2PMessage? decode(dynamic raw) {
    try {
      final map = jsonDecode(raw.toString()) as Map<String, dynamic>;
      final type = map['type'] as String?;
      if (type == null) return null;
      final copy = Map<String, dynamic>.from(map)..remove('type');
      return P2PMessage(type, copy);
    } catch (_) {
      return null;
    }
  }
}

class P2PSession {
  HttpServer? _server;
  WebSocket? _socket;
  RawDatagramSocket? _udpBroadcast;
  Timer? _beaconTimer;
  Timer? _pingTimer;

  final _messagesController = StreamController<P2PMessage>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final _discoveryController =
      StreamController<List<DiscoveredGame>>.broadcast();
  final Map<String, DiscoveredGame> _discovered = {};

  bool isHost = false;
  bool isConnected = false;
  String? hostIp;
  int port = kDefaultP2PPort;
  String joinCode = '';
  String peerName = 'Opponent';

  Stream<P2PMessage> get messages => _messagesController.stream;
  Stream<bool> get connectionChanges => _connectionController.stream;
  Stream<List<DiscoveredGame>> get discoveredGames =>
      _discoveryController.stream;

  String get qrPayload => jsonEncode({
    'app': 'offline_chess',
    'ip': hostIp ?? '',
    'port': port,
    'code': joinCode,
  });

  /// Returns the most likely local Wi-Fi / hotspot IPv4 addresses.
  static Future<List<String>> getLocalIps() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('169.254.')) continue; // skip link-local
          ips.add(ip);
        }
      }
      // Prefer common hotspot/LAN prefixes first.
      ips.sort((a, b) => _ipPriority(a).compareTo(_ipPriority(b)));
    } catch (_) {}
    return ips;
  }

  static int _ipPriority(String ip) {
    if (ip.startsWith('192.168.43.') || ip.startsWith('192.168.137.'))
      return 0; // hotspot
    if (ip.startsWith('192.168.')) return 1;
    if (ip.startsWith('10.')) return 2;
    if (ip.startsWith('172.')) return 3;
    return 4;
  }

  /// Start hosting an offline LAN/Hotspot game server.
  Future<void> startHost({
    required String hostName,
    required TimeControl timeControl,
    required String hostColor, // "white" or "black"
    int preferredPort = kDefaultP2PPort,
    bool enableBroadcast = true,
  }) async {
    await close();
    isHost = true;
    joinCode = (1000 + Random().nextInt(9000)).toString();

    final ips = await getLocalIps();
    hostIp = ips.isNotEmpty ? ips.first : '127.0.0.1';

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort);
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    port = _server!.port;

    _server!.listen((HttpRequest req) async {
      if (req.uri.path != '/chess' ||
          !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response
          ..statusCode = HttpStatus.ok
          ..write('Offline Chess P2P Server')
          ..close();
        return;
      }

      if (_socket != null) {
        req.response
          ..statusCode = HttpStatus.conflict
          ..write('Room already full')
          ..close();
        return;
      }

      try {
        final ws = await WebSocketTransformer.upgrade(req);
        _attachSocket(ws);

        // Host waits for client's join message to respond with game_start.
        _pendingGameStart = {
          'hostName': hostName,
          'timeControl': timeControl.toJson(),
          'hostColor': hostColor,
          'guestColor': hostColor == 'white' ? 'black' : 'white',
        };
      } catch (_) {
        try {
          req.response.statusCode = HttpStatus.internalServerError;
          await req.response.close();
        } catch (_) {}
      }
    });

    if (enableBroadcast) {
      await _startBeacon(
        hostName: hostName,
        timeControlLabel: timeControl.label,
      );
    }
  }

  Map<String, dynamic>? _pendingGameStart;

  Future<void> _startBeacon({
    required String hostName,
    required String timeControlLabel,
  }) async {
    try {
      _udpBroadcast = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _udpBroadcast!.broadcastEnabled = true;

      final payload = utf8.encode(
        jsonEncode({
          'app': 'offline_chess_beacon',
          'ip': hostIp,
          'port': port,
          'code': joinCode,
          'hostName': hostName,
          'tc': timeControlLabel,
        }),
      );

      void broadcast() {
        if (isConnected) return;
        try {
          _udpBroadcast?.send(
            payload,
            InternetAddress('255.255.255.255'),
            kDiscoveryPort,
          );
          if (hostIp != null && hostIp!.contains('.')) {
            final parts = hostIp!.split('.');
            if (parts.length == 4) {
              final subnetBroadcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
              _udpBroadcast?.send(
                payload,
                InternetAddress(subnetBroadcast),
                kDiscoveryPort,
              );
            }
          }
        } catch (_) {}
      }

      broadcast();
      _beaconTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
        broadcast();
      });
    } catch (e) {
      debugPrint('UDP beacon unavailable: $e');
    }
  }

  /// Listen for nearby hosted games over the same Wi-Fi/Hotspot subnet.
  Future<void> startDiscovery() async {
    stopDiscovery();
    _discovered.clear();
    try {
      _udpBroadcast = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        kDiscoveryPort,
        reuseAddress: true,
      );
      _udpBroadcast!.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = _udpBroadcast?.receive();
        if (dg == null) return;
        try {
          final map = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
          if (map['app'] != 'offline_chess_beacon') return;
          final ip = (map['ip'] as String?)?.isNotEmpty == true
              ? map['ip'] as String
              : dg.address.address;
          final game = DiscoveredGame(
            ip: ip,
            port: (map['port'] as num?)?.toInt() ?? kDefaultP2PPort,
            code: map['code'] as String? ?? '',
            hostName: map['hostName'] as String? ?? 'Host',
            timeControlLabel: map['tc'] as String? ?? '10 min',
            lastSeen: DateTime.now(),
          );
          _discovered[game.id] = game;
          _pruneAndEmitDiscovery();
        } catch (_) {}
      });
      _beaconTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        _pruneAndEmitDiscovery();
      });
    } catch (e) {
      debugPrint('Discovery listener unavailable: $e');
    }
  }

  void _pruneAndEmitDiscovery() {
    final now = DateTime.now();
    _discovered.removeWhere((_, g) => now.difference(g.lastSeen).inSeconds > 6);
    _discoveryController.add(_discovered.values.toList());
  }

  void stopDiscovery() {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _udpBroadcast?.close();
    _udpBroadcast = null;
  }

  /// Connect to a hosted offline LAN/Hotspot game.
  Future<P2PMessage> joinHost({
    required String ip,
    required int port,
    required String code,
    required String guestName,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    await close();
    isHost = false;
    hostIp = ip.trim();
    this.port = port;
    joinCode = code.trim();

    final ws = await WebSocket.connect('ws://$hostIp:$port/chess')
        .timeout(timeout);
    _attachSocket(ws);

    final completer = Completer<P2PMessage>();
    late final StreamSubscription<P2PMessage> sub;
    sub = messages.listen((msg) {
      if (msg.type == 'game_start' || msg.type == 'join_error') {
        if (!completer.isCompleted) completer.complete(msg);
        sub.cancel();
      }
    });

    send('join', {'code': joinCode, 'name': guestName});

    try {
      final response = await completer.future.timeout(timeout);
      if (response.type == 'join_error') {
        await close();
        throw Exception(response.data['reason'] ?? 'Rejected by host');
      }
      peerName = response.data['hostName'] as String? ?? 'Host';
      return response;
    } catch (e) {
      await sub.cancel();
      await close();
      rethrow;
    }
  }

  void _attachSocket(WebSocket ws) {
    _socket = ws;
    _socket!.listen(
      (raw) {
        final msg = P2PMessage.decode(raw);
        if (msg == null) return;

        if (msg.type == 'ping') {
          send('pong');
          return;
        }
        if (msg.type == 'pong') return;

        if (isHost && msg.type == 'join') {
          final clientCode = (msg.data['code'] as String? ?? '').trim();
          if (joinCode.isNotEmpty && clientCode != joinCode) {
            send('join_error', {'reason': 'Invalid 4-digit room code'});
            Future.delayed(const Duration(milliseconds: 120), () {
              _socket?.close();
              _socket = null;
            });
            return;
          }
          peerName = msg.data['name'] as String? ?? 'Opponent';
          isConnected = true;
          stopDiscovery();
          _connectionController.add(true);
          if (_pendingGameStart != null) {
            send('game_start', {..._pendingGameStart!, 'guestName': peerName});
            _pendingGameStart = null;
          }
        } else if (!isHost && msg.type == 'game_start') {
          isConnected = true;
          _connectionController.add(true);
        }

        _messagesController.add(msg);
      },
      onDone: () {
        _socket = null;
        if (isConnected) {
          isConnected = false;
          _connectionController.add(false);
        }
      },
      onError: (_) {
        _socket = null;
        if (isConnected) {
          isConnected = false;
          _connectionController.add(false);
        }
      },
    );

    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_socket != null) send('ping');
    });
  }

  void send(String type, [Map<String, dynamic> data = const {}]) {
    try {
      _socket?.add(P2PMessage(type, data).encode());
    } catch (_) {}
  }

  Future<void> close() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    stopDiscovery();
    isConnected = false;
    _pendingGameStart = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;
  }

  Future<void> dispose() async {
    await close();
    await _messagesController.close();
    await _connectionController.close();
    await _discoveryController.close();
  }
}
