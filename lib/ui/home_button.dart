import 'package:flutter/material.dart';

import '../app_state.dart';
import 'theme.dart';

/// «الرئيسية» on every page but the first (owner 2026-11-29): back to the search page,
/// closing whatever was opened on top of it.
class HomeButton extends StatelessWidget {
  const HomeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return IconButton(
      key: const ValueKey('home-button'),
      tooltip: app.s.home,
      icon: const Icon(Icons.home_outlined, color: AppColors.gold),
      onPressed: () {
        Navigator.of(context).popUntil((r) => r.isFirst);
        app.goHome();
      },
    );
  }
}
