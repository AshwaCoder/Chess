import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_chess_app/models/chess_models.dart';
import 'package:offline_chess_app/services/p2p_service.dart';

void main() {
  test(
    'P2PSession host and client exchange handshake and moves over localhost',
    () async {
      final host = P2PSession();
      final client = P2PSession();

      try {
        await host.startHost(
          hostName: 'HostPlayer',
          timeControl: TimeControl.presets[5],
          hostColor: 'white',
          preferredPort: 0,
          enableBroadcast: false,
        );

        final hostMoveCompleter = Completer<P2PMessage>();
        final hostSub = host.messages.listen((msg) {
          if (msg.type == 'move' && !hostMoveCompleter.isCompleted) {
            hostMoveCompleter.complete(msg);
          }
        });

        final startMsg = await client.joinHost(
          ip: '127.0.0.1',
          port: host.port,
          code: host.joinCode,
          guestName: 'GuestPlayer',
        );

        expect(startMsg.type, equals('game_start'));
        expect(startMsg.data['hostName'], equals('HostPlayer'));
        expect(startMsg.data['guestColor'], equals('black'));
        expect(host.isConnected, isTrue);
        expect(client.isConnected, isTrue);

        client.send('move', {'from': 'e7', 'to': 'e5'});
        final received = await hostMoveCompleter.future.timeout(
          const Duration(seconds: 3),
        );
        expect(received.data['from'], equals('e7'));
        expect(received.data['to'], equals('e5'));

        await hostSub.cancel();
      } finally {
        await client.dispose();
        await host.dispose();
      }
    },
  );

  test('P2PSession rejects invalid room code', () async {
    final host = P2PSession();
    final client = P2PSession();

    try {
      await host.startHost(
        hostName: 'HostPlayer',
        timeControl: TimeControl.presets[5],
        hostColor: 'white',
        preferredPort: 0,
        enableBroadcast: false,
      );

      final badCode = host.joinCode == '0000' ? '1111' : '0000';
      await expectLater(
        client.joinHost(
          ip: '127.0.0.1',
          port: host.port,
          code: badCode,
          guestName: 'Intruder',
        ),
        throwsException,
      );
      expect(host.isConnected, isFalse);
    } finally {
      await client.dispose();
      await host.dispose();
    }
  });
}
