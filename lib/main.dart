import 'package:lux/chat/chat_page.dart';
import 'package:lux/link/platform_optical_link.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const LuxApp());
}

class LuxApp extends StatelessWidget {
  const LuxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lux',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
      ),
      home: ChatPage(link: PlatformOpticalLink()),
    );
  }
}
