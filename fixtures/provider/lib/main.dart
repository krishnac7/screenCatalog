import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class Basket extends ChangeNotifier {
  int items = 3;
}

void main() => runApp(
      MultiProvider(
        providers: [ChangeNotifierProvider(create: (_) => Basket())],
        child: const BasketApp(),
      ),
    );

class BasketApp extends StatelessWidget {
  const BasketApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: Scaffold(
          body: Center(child: Text('${context.watch<Basket>().items} items')),
        ),
      );
}
