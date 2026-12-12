import 'package:flutter_test/flutter_test.dart';
import 'package:lux/chat/chat_controller.dart';

import 'fake_optical_link.dart';

void main() {
  group('ChatController', () {
    late FakeOpticalLink link;
    late ChatController controller;

    tearDown(() {
      controller.dispose();
    });

    Future<void> start({bool cameraAvailable = true}) async {
      link = FakeOpticalLink(cameraAvailable: cameraAvailable);
      controller = ChatController(link);
      await controller.start();
    }

    test(
      'send of empty or punctuation does not add messages or call link.send',
      () async {
        await start();

        await controller.send('');
        await controller.send('!!!');

        expect(controller.messages, isEmpty);
        expect(link.sendCalls, isEmpty);
      },
    );

    test('send of città adds outgoing CITTA and is sending until the link finishes', () async {
      await start();

      final pending = controller.send('città');

      expect(controller.messages, hasLength(1));
      expect(controller.messages.single.text, 'CITTA');
      expect(controller.messages.single.outgoing, isTrue);
      expect(controller.status, ChatStatus.sending);
      expect(link.sendCalls, ['CITTA']);

      link.pendingSends.single.complete();
      await pending;

      expect(controller.status, ChatStatus.listening);
      expect(controller.canSend, isTrue);
    });

    test('a second send while the first is in progress is ignored', () async {
      await start();

      final pending = controller.send('ciao');
      await controller.send('mondo');

      expect(controller.messages, hasLength(1));
      expect(controller.messages.single.text, 'CIAO');
      expect(controller.messages.single.outgoing, isTrue);
      expect(link.sendCalls, ['CIAO']);
      expect(controller.status, ChatStatus.sending);

      link.pendingSends.single.complete();
      await pending;

      expect(controller.status, ChatStatus.listening);
    });

    test('an incoming event appends an incoming message', () async {
      await start();

      link.emitIncoming('PRONTO');

      expect(controller.messages, hasLength(1));
      expect(controller.messages.single.text, 'PRONTO');
      expect(controller.messages.single.outgoing, isFalse);
    });

    test(
      'camera unavailable makes status cameraUnavailable and ignores send',
      () async {
        await start(cameraAvailable: false);

        expect(controller.status, ChatStatus.cameraUnavailable);
        expect(controller.canSend, isFalse);

        await controller.send('ciao');

        expect(controller.messages, isEmpty);
        expect(link.sendCalls, isEmpty);
        expect(controller.status, ChatStatus.cameraUnavailable);
      },
    );

    test(
      'camera becoming available restores listening when no send is running',
      () async {
        await start(cameraAvailable: false);
        expect(controller.status, ChatStatus.cameraUnavailable);

        link.setCameraAvailable(true);

        expect(controller.status, ChatStatus.listening);
        expect(controller.canSend, isTrue);
      },
    );

    test(
      'camera loss during send stays sending until the send finishes',
      () async {
        await start();
        final pending = controller.send('CIAO');
        expect(controller.status, ChatStatus.sending);

        link.setCameraAvailable(false);

        expect(controller.status, ChatStatus.sending);

        link.pendingSends.single.complete();
        await pending;

        expect(controller.status, ChatStatus.cameraUnavailable);
        expect(controller.canSend, isFalse);
      },
    );
  });
}
