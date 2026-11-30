// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    Widget heading(String label) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(
            label,
            style: text.labelLarge?.copyWith(color: scheme.primary),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          heading('Garden'),
          const ListTile(
            title: Text('Plot name'),
            subtitle: Text('Mill Lane, plot 14'),
            trailing: Icon(Icons.chevron_right),
          ),
          const ListTile(
            title: Text('Units'),
            subtitle: Text('Litres, centimetres, kilograms'),
            trailing: Icon(Icons.chevron_right),
          ),
          heading('Reminders'),
          SwitchListTile(
            title: const Text('Watering reminders'),
            subtitle: const Text('When a bed has been dry for two days'),
            value: true,
            onChanged: (_) {},
          ),
          SwitchListTile(
            title: const Text('Frost warnings'),
            subtitle: const Text('The evening before, from the local forecast'),
            value: false,
            onChanged: (_) {},
          ),
          heading('Data'),
          const ListTile(
            title: Text('Export journal'),
            subtitle: Text('A CSV file of every entry'),
            trailing: Icon(Icons.ios_share_outlined),
          ),
          const ListTile(
            title: Text('Build'),
            subtitle: Text(
              String.fromEnvironment('PLOT_ENV', defaultValue: 'local'),
            ),
          ),
          ListTile(
            title: Text(
              'Delete this plot',
              style: TextStyle(color: scheme.error),
            ),
            subtitle: const Text('Removes beds and entries from this device'),
          ),
        ],
      ),
    );
  }
}
