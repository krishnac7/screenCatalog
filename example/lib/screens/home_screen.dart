// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../data.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final garden = GardenScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This week', style: text.titleLarge),
            Text(
              garden.gardenName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sort beds',
            icon: const Icon(Icons.tune),
            onPressed: () => showSortSheet(context),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pushNamed(context, '/entry/new'),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Log entry'),
      ),
      body: FutureBuilder<List<Bed>>(
        future: garden.beds(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            final error = snapshot.error;
            return _Notice(
              icon: Icons.cloud_off_outlined,
              title: 'Journal unavailable',
              body: error is GardenUnavailable
                  ? error.message
                  : 'Something went wrong.',
              action: 'Try again',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final beds = snapshot.data!;
          if (beds.isEmpty) {
            return const _Notice(
              icon: Icons.grass_outlined,
              title: 'No beds yet',
              body: 'Add the first bed to start a journal for it.',
              action: 'Add a bed',
            );
          }
          final journal = garden.journal();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              for (final bed in beds) ...[
                _BedCard(bed: bed),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              Text('Journal', style: text.titleMedium),
              const SizedBox(height: 4),
              for (final entry in journal)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Text(entry.emoji, style: const TextStyle(fontSize: 24)),
                  title: Text(entry.title),
                  subtitle: Text(entry.detail),
                  trailing: Text(
                    entry.day,
                    style: text.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> showSortSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text('Sort beds by',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final (label, selected) in const [
            ('Nearest harvest', true),
            ('Needs water first', false),
            ('Name', false),
          ])
            ListTile(
              title: Text(label),
              trailing: selected ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class _BedCard extends StatelessWidget {
  const _BedCard({required this.bed});

  final Bed bed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, '/bed'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bed.emoji, style: const TextStyle(fontSize: 30)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(bed.crop, style: text.titleMedium),
                        Text(
                          bed.name,
                          style: text.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    bed.daysToHarvest <= 7
                        ? 'Ready in ${bed.daysToHarvest} d'
                        : '${bed.daysToHarvest} days',
                    style: text.labelLarge?.copyWith(
                      color: bed.daysToHarvest <= 7
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: bed.progress,
                  minHeight: 6,
                  backgroundColor: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 12),
              Text(bed.note, style: text.bodyMedium),
              if (bed.needsWater) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.water_drop_outlined,
                        size: 16, color: scheme.tertiary),
                    const SizedBox(width: 6),
                    Text(
                      'Dry since Thursday',
                      style: text.labelMedium?.copyWith(color: scheme.tertiary),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(title, style: text.titleLarge),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.tonal(onPressed: () {}, child: Text(action)),
          ],
        ),
      ),
    );
  }
}
