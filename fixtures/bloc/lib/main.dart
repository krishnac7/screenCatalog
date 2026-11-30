import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class TimerCubit extends Cubit<int> {
  TimerCubit() : super(25);
}

void main() => runApp(const FocusApp());

class FocusApp extends StatelessWidget {
  const FocusApp({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => TimerCubit(),
        child: MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          home: Scaffold(
            body: Center(
              child: BlocBuilder<TimerCubit, int>(
                builder: (context, minutes) => Text('$minutes minutes'),
              ),
            ),
          ),
        ),
      );
}
