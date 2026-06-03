import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const AppBlockerApp());
}

class AppBlockerApp extends StatelessWidget {
  const AppBlockerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App Blocker',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
