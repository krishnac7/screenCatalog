// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class NewEntryScreen extends StatefulWidget {
  const NewEntryScreen({super.key});

  @override
  State<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends State<NewEntryScreen> {
  final _title = TextEditingController(text: 'Watered beds A and D');
  final _amount = TextEditingController();
  String _kind = 'Watering';
  bool _remind = true;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Log entry')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('What did you do?', style: text.labelLarge),
          const SizedBox(height: 8),
          TextField(controller: _title),
          const SizedBox(height: 20),
          Text('Kind', style: text.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final kind in const [
                'Watering',
                'Sowing',
                'Harvest',
                'Pests'
              ])
                ChoiceChip(
                  label: Text(kind),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Amount', style: text.labelLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              hintText: '18',
              suffixText: 'litres',
              errorText: 'Enter how much water you used',
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me in three days'),
            subtitle: const Text('Tuesday, 7:30 in the morning'),
            value: _remind,
            onChanged: (value) => setState(() => _remind = value),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text('Save entry'),
          ),
        ],
      ),
    );
  }
}
