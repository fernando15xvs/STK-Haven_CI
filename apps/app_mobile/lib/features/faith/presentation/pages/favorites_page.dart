import 'package:flutter/material.dart';
import 'reflection_history_page.dart';

/// Compatibility route; all saved passages share a single destination.
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) => const ReflectionHistoryPage();
}
