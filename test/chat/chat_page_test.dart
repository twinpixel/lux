import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lux/chat/chat_page.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_optical_link.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const wakelockToggle =
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
  const wakelockMacOS = MethodChannel('wakelock_plus_macos');
  const wakelockCodec = StandardMessageCodec();

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
      wakelockToggle,
      (message) async => wakelockCodec.encodeMessage(<Object?>[]),
    );
    messenger.setMockMethodCallHandler(wakelockMacOS, (call) async => null);
  });

  Future<FakeOpticalLink> pumpPage(
    WidgetTester tester, {
    bool cameraAvailable = true,
  }) async {
    final link = FakeOpticalLink(cameraAvailable: cameraAvailable);
    await tester.pumpWidget(MaterialApp(home: ChatPage(link: link)));
    await tester.pump();
    return link;
  }

  TextField composer(WidgetTester tester) {
    return tester.widget<TextField>(find.byKey(const ValueKey('composer')));
  }

  Align alignmentOf(WidgetTester tester, String text) {
    return tester.widget<Align>(
      find.ancestor(of: find.text(text), matching: find.byType(Align)),
    );
  }

  IconButton sendButton(WidgetTester tester) {
    return tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.send),
        matching: find.byType(IconButton),
      ),
    );
  }

  testWidgets('shows title Lux and status In ascolto', (tester) async {
    await pumpPage(tester);

    expect(find.text('Lux'), findsOneWidget);
    expect(find.text('In ascolto'), findsOneWidget);
  });

  testWidgets('typing città into the composer shows CITTA', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(const ValueKey('composer')), 'città');
    await tester.pump();

    expect(composer(tester).controller!.text, 'CITTA');
  });

  testWidgets('typing more than 31 letters leaves 31', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(const ValueKey('composer')), 'a' * 40);
    await tester.pump();

    expect(composer(tester).controller!.text, 'A' * 31);
    expect(composer(tester).controller!.text.length, 31);
  });

  testWidgets(
    'tapping send shows the outgoing message until the link finishes',
    (tester) async {
      final link = await pumpPage(tester);
      await tester.enterText(find.byKey(const ValueKey('composer')), 'città');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      expect(alignmentOf(tester, 'CITTA').alignment, Alignment.centerRight);
      expect(find.text('Invio\u2026'), findsOneWidget);

      link.pendingSends.single.complete();
      await tester.pump();

      expect(find.text('In ascolto'), findsOneWidget);
      expect(find.text('Invio\u2026'), findsNothing);
      expect(composer(tester).controller!.text, isEmpty);
    },
  );

  testWidgets('an incoming message is aligned to the left', (tester) async {
    final link = await pumpPage(tester);

    link.emitIncoming('PRONTO');
    await tester.pump();

    expect(alignmentOf(tester, 'PRONTO').alignment, Alignment.centerLeft);
  });

  testWidgets('camera unavailable shows the status and disables send', (
    tester,
  ) async {
    await pumpPage(tester, cameraAvailable: false);

    expect(find.text('Camera non disponibile'), findsOneWidget);
    expect(sendButton(tester).onPressed, isNull);
  });
}
