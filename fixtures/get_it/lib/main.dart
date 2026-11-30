import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

class Weather {
  String today() => 'Dry, 14 degrees';
}

void main() {
  GetIt.I.registerSingleton<Weather>(Weather());
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: Scaffold(body: Center(child: Text(GetIt.I<Weather>().today()))),
      );
}
