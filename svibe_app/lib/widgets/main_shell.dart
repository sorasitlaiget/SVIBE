import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme.dart';

class MainShell extends StatelessWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/wardrobe')) return 1;
    if (location.startsWith('/plan')) return 2;
    if (location.startsWith('/profile')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentIndex(context);

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: SvibeColors.white,
          border: Border(
            top: BorderSide(color: SvibeColors.border, width: 0.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _tab(context, 0, Icons.home_outlined, Icons.home, 'Home',
                    current, '/home'),
                _tab(context, 1, Icons.checkroom_outlined, Icons.checkroom,
                    'Closet', current, '/wardrobe'),
                _tab(context, 2, Icons.calendar_today_outlined,
                    Icons.calendar_today, 'Plan', current, '/plan'),
                _tab(context, 3, Icons.person_outlined, Icons.person,
                    'Profile', current, '/profile'),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: current == 1
          ? FloatingActionButton(
              backgroundColor: SvibeColors.pink,
              foregroundColor: SvibeColors.white,
              onPressed: () => context.push('/camera'),
              child: const Icon(Icons.camera_alt),
            )
          : null,
    );
  }

  Widget _tab(BuildContext context, int index, IconData icon,
      IconData activeIcon, String label, int current, String route) {
    final selected = current == index;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.go(route),
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              color: selected ? SvibeColors.ink : SvibeColors.textSecondary,
              size: 24,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.poppins(
                color:
                    selected ? SvibeColors.ink : SvibeColors.textSecondary,
                fontSize: 10,
                fontWeight:
                    selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            // Pink dot indicator
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: selected ? SvibeColors.pink : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
