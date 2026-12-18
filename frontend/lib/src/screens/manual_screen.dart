import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

class ManualScreen extends StatelessWidget {
  const ManualScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manual')),
      body: FutureBuilder<String>(
        future: rootBundle.loadString('assets/manual.md'),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('The manual could not be loaded.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Markdown(
              data: snapshot.data!, padding: const EdgeInsets.all(24));
        },
      ),
    );
  }
}
