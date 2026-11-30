import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

void main() => runApp(const LibraryApp());

final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const _Page('Shelves'),
      routes: [
        GoRoute(
            path: 'loans', builder: (context, state) => const _Page('Loans')),
        GoRoute(
          path: 'book/:id',
          builder: (context, state) =>
              _Page('Book ${state.pathParameters['id']}'),
        ),
      ],
    ),
    GoRoute(
        path: '/account', builder: (context, state) => const _Page('Account')),
  ],
);

class LibraryApp extends StatelessWidget {
  const LibraryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        routerConfig: router,
      );
}

class _Page extends StatelessWidget {
  const _Page(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(title)), body: Center(child: Text(title)));
}
