import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/services/backend_manager.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/state/auth_provider.dart';
import 'features/auth/views/login_screen.dart';
import 'features/dashboard/views/main_dashboard_screen.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));

  // Production-grade crash shield replacing default red/grey box with studio recovery tile
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return const Material(
      color: Color(0xFF0E1017),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.architecture_rounded,
                size: 40,
                color: Color(0xFFF3B9A8),
              ),
              SizedBox(height: 12),
              Text(
                'Studio Layout Refreshing...',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };

  await StorageService.init();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('Firebase not initialized or credentials missing: $e');
  }
  await BackendManager.instance.init();

  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => AuthProvider())],
      child: const AssistInteriorsApp(),
    ),
  );
}

/// Custom fluid scroll behavior enabling multi-pointer dragging and iOS-style elastic overscroll
class StudioScrollBehavior extends MaterialScrollBehavior {
  const StudioScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.trackpad,
  };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

class AssistInteriorsApp extends StatelessWidget {
  const AssistInteriorsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = auth.isDarkMode;
    final overlay = isDark ? AppTheme.darkOverlay : AppTheme.lightOverlay;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: auth.themeMode,
        themeAnimationDuration: Duration.zero,
        scrollBehavior: const StudioScrollBehavior(),
        builder: (context, child) {
          final mediaQuery = MediaQuery.of(context);
          final scaledMediaQuery = mediaQuery.copyWith(
            textScaler: TextScaler.linear(
              mediaQuery.textScaler.scale(1.0) * 1.10,
            ),
          );
          final isSuspended = auth.isSuspendedSession;
          Widget content = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: child ?? const SizedBox.shrink(),
          );
          if (isSuspended) {
            const greyscaleMatrix = ColorFilter.matrix(<double>[
              0.2126, 0.7152, 0.0722, 0, 0, //
              0.2126, 0.7152, 0.0722, 0, 0, //
              0.2126, 0.7152, 0.0722, 0, 0, //
              0, 0, 0, 1, 0, //
            ]);
            content = Stack(
              fit: StackFit.expand,
              children: [
                AbsorbPointer(
                  absorbing: true,
                  child: ColorFiltered(
                    colorFilter: greyscaleMatrix,
                    child: Opacity(opacity: 0.45, child: content),
                  ),
                ),
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Material(
                        color: isDark
                            ? const Color(0xFF181B24)
                            : Colors.white,
                        elevation: 8,
                        borderRadius: BorderRadius.circular(6.0),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.pause_circle_filled_rounded,
                                size: 42,
                                color: Colors.grey,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Account Suspended',
                                key: const Key('suspended_session_banner'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Your access has been paused by the Proprietor. All actions are disabled until your account is reactivated.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 40,
                                child: OutlinedButton.icon(
                                  key: const Key('suspended_sign_out_btn'),
                                  onPressed: auth.logout,
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Sign Out',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          return MediaQuery(data: scaledMediaQuery, child: content);
        },
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: (auth.isAuthenticated || auth.isSuspendedSession)
              ? const MainDashboardScreen(key: ValueKey('main_dashboard'))
              : const LoginScreen(key: ValueKey('login_screen')),
        ),
      ),
    );
  }
}
