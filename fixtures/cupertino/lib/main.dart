import 'package:flutter/cupertino.dart';

void main() => runApp(const NotesApp());

class NotesApp extends StatelessWidget {
  const NotesApp({super.key});

  @override
  Widget build(BuildContext context) => CupertinoApp(
        routes: {
          '/': (context) => const CupertinoPageScaffold(
                navigationBar: CupertinoNavigationBar(middle: Text('Notes')),
                child: Center(child: Text('Three notes')),
              ),
          '/about': (context) => const CupertinoPageScaffold(
                navigationBar: CupertinoNavigationBar(middle: Text('About')),
                child: Center(child: Text('Version 1')),
              ),
        },
      );
}
