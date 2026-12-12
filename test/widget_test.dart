import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lux/main.dart';
import 'package:material_ui/material_ui.dart';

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
    messenger.setMockMethodCallHandler(const MethodChannel('lux/torch'), (
      call,
    ) async {
      return null;
    });
    messenger.setMockStreamHandler(
      const EventChannel('lux/frames'),
      MockStreamHandler.inline(
        onListen: (Object? arguments, MockStreamHandlerEventSink events) {},
        onCancel: (Object? arguments) {},
      ),
    );
  });

  testWidgets('the app opens on the chat', (WidgetTester tester) async {
    await tester.pumpWidget(const LuxApp());
    await tester.pump();

    expect(find.text('Lux'), findsOneWidget);
    expect(find.text('In ascolto'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer')), findsOneWidget);
  });
}
