import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_controller.dart';
import 'core/repository.dart';
import 'screens/root_shell.dart';
import 'theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const TabloomApp());
}

class TabloomApp extends StatefulWidget {
  const TabloomApp({super.key});

  @override
  State<TabloomApp> createState() => _TabloomAppState();
}

class _TabloomAppState extends State<TabloomApp> {
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AppController(AppRepository());
    _controller.init();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: _controller,
      child: MaterialApp(
        title: 'Tabloom',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const _LaunchGate(),
      ),
    );
  }
}

class _LaunchGate extends StatelessWidget {
  const _LaunchGate();

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    if (!c.initialized) return const _SplashView();
    if (c.initError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 50,
                  color: AppColors.amber,
                ),
                const SizedBox(height: 18),
                Text(
                  '还没能点亮曲谱',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                Text(
                  c.initError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () => c.init(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('再试一次'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const RootShell();
  }
}

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.6, -0.75),
            radius: 1.5,
            colors: [AppColors.teal.withValues(alpha: 0.20), AppColors.bg],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.amber,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x55F3A83B),
                      blurRadius: 34,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.waves_rounded,
                  size: 38,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 22),
              Text('Tabloom', style: serifDisplay(context, size: 40)),
              const SizedBox(height: 6),
              const Text(
                '让光，替你数拍。',
                style: TextStyle(
                  color: AppColors.muted,
                  letterSpacing: 2.6,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 28),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.amber,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
