import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final greetingProvider = Provider<String>((ref) => 'Good morning');

void main() => runApp(const ProviderScope(child: GreetingApp()));

class GreetingApp extends ConsumerWidget {
  const GreetingApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: Scaffold(body: Center(child: Text(ref.watch(greetingProvider)))),
      );
}
