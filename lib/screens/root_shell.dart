import 'package:flutter/material.dart';

import '../theme.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'practice_screen.dart';
import 'settings_screen.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(onOpenPractice: () => setState(() => _tab = 2)),
          LibraryScreen(onOpenHome: () => setState(() => _tab = 0)),
          const PracticeScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: NavigationBar(
          height: 66,
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.amber.withValues(alpha: 0.18),
          selectedIndex: _tab,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) {
            FocusScope.of(context).unfocus();
            setState(() => _tab = i);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.play_circle_outline_rounded),
              selectedIcon: Icon(
                Icons.play_circle_fill_rounded,
                color: AppColors.amber,
              ),
              label: '演奏',
            ),
            NavigationDestination(
              icon: Icon(Icons.library_music_outlined),
              selectedIcon: Icon(
                Icons.library_music_rounded,
                color: AppColors.amber,
              ),
              label: '曲库',
            ),
            NavigationDestination(
              icon: Icon(Icons.graphic_eq_rounded),
              selectedIcon: Icon(
                Icons.graphic_eq_rounded,
                color: AppColors.amber,
              ),
              label: '跟弹',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_rounded),
              selectedIcon: Icon(Icons.tune_rounded, color: AppColors.amber),
              label: '设置',
            ),
          ],
        ),
      ),
    );
  }
}
