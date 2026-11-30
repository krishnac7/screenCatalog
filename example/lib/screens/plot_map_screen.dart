// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A screen with the kinds of content a test cannot produce on its own: a
/// photo and an avatar from the network, and a native map view.
class PlotMapScreen extends StatelessWidget {
  const PlotMapScreen({super.key});

  static const String mapViewType = 'plugins.flutter.io/google_maps';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final Widget map = defaultTargetPlatform == TargetPlatform.android
        ? const AndroidView(viewType: mapViewType)
        : const UiKitView(viewType: mapViewType);
    return Scaffold(
      appBar: AppBar(title: const Text('Mill Lane, plot 14')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                'https://images.example.com/plots/14/640x360.jpg',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
              backgroundImage:
                  NetworkImage('https://images.example.com/avatar/ines.png'),
            ),
            title: const Text('Ines Okafor'),
            subtitle: const Text('Plot holder since 2019'),
          ),
          const SizedBox(height: 8),
          Text('Where it is', style: text.titleMedium),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 240,
              child: Stack(
                children: [
                  Positioned.fill(child: map),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: FilledButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.directions_walk),
                      label: const Text('Directions'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
