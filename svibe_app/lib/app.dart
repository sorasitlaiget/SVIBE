import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'core/router.dart';

class SvibeApp extends StatelessWidget {
  const SvibeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Svibe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routerConfig: appRouter,
    );
  }
}
