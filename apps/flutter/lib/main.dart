import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const HealthExpertRoot(title: 'HealthExpert'));
}

/// The app root. The key gate, chat and surface views replace this
/// placeholder in the UI task.
class HealthExpertRoot extends StatelessWidget {
  const HealthExpertRoot({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: title,
      home: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const SizedBox.shrink(),
      ),
    );
  }
}
