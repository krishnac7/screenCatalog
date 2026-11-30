// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: const Text('🌱', style: TextStyle(fontSize: 28)),
              ),
              const SizedBox(height: 28),
              Text(
                'A journal for\nevery bed.',
                style: text.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Log what you sow, water and pick. See what is ready this '
                'week and what needs you first.',
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pushReplacementNamed(context, '/'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                child: const Text('Start with one bed'),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'Stays on this device. No account.',
                  style:
                      text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
