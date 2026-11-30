import 'package:flutter/material.dart';

void main() => runApp(const ShopApp());

class ShopApp extends StatelessWidget {
  const ShopApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        onGenerateRoute: (settings) {
          switch (settings.name) {
            case '/':
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => const _Page('Shop'),
              );
            case '/basket':
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => const _Page('Basket'),
              );
          }
          return null;
        },
      );
}

class _Page extends StatelessWidget {
  const _Page(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(title)), body: Center(child: Text(title)));
}
