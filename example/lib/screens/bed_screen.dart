// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class BedScreen extends StatelessWidget {
  const BedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tomatoes 🍅'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Tasks'),
              Tab(text: 'Harvest'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    for (final (value, label) in const [
                      ('21', 'days to harvest'),
                      ('6', 'plants'),
                      ('1.4 m', 'tallest'),
                    ])
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(value, style: text.headlineSmall),
                            Text(
                              label,
                              style: text.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('Notes', style: text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'Planted out on 14 May after the last frost. Variety is '
                  'Gardener\'s Delight, two cordons per cane. Feed weekly '
                  'once the second truss has set.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 24),
                Text('Watering', style: text.titleMedium),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (day, litres) in const [
                      ('M', 4.0),
                      ('T', 0.0),
                      ('W', 6.0),
                      ('T', 2.0),
                      ('F', 0.0),
                      ('S', 8.0),
                      ('S', 3.0),
                    ])
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              height: 8 + litres * 9,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: litres == 0
                                    ? scheme.outlineVariant
                                    : scheme.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(day, style: text.labelSmall),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const Center(child: Text('Tasks')),
            const Center(child: Text('Harvest')),
          ],
        ),
      ),
    );
  }
}
