import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'core/router/app_router.dart';
import 'core/services/app_update_service.dart';
import 'core/services/daily_verse_service.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_update_dialog.dart';
import 'core/widgets/jood_splash_overlay.dart';
import 'features/settings/presentation/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Global Error Handlers (Prevents silent crashes)
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
    return true;
  };

  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.jood.quran.audio',
      androidNotificationChannelName: 'تلاوة القرآن الكريم',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'mipmap/ic_launcher',
    );
  } catch (error, stack) {
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
  }
  runApp(
    const ProviderScope(
      child: JoodQuranApp(enableUpdateCheck: true),
    ),
  );
}

class JoodQuranApp extends ConsumerStatefulWidget {
  final bool enableUpdateCheck;
  final bool showSplash;

  const JoodQuranApp({
    super.key,
    this.enableUpdateCheck = false,
    this.showSplash = true,
  });

  @override
  ConsumerState<JoodQuranApp> createState() => _JoodQuranAppState();
}

class _JoodQuranAppState extends ConsumerState<JoodQuranApp> {
  bool _startupTasksStarted = false;
  Timer? _startupTimer;

  @override
  void initState() {
    super.initState();
    if (widget.enableUpdateCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduleStartupTasks();
      });
    }
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    super.dispose();
  }

  void _scheduleStartupTasks() {
    if (_startupTasksStarted || !mounted) return;
    _startupTasksStarted = true;
    unawaited(DailyVerseService.syncHomeWidget());
    final notifications = NotificationService.initialize().then(
      (_) => true,
      onError: (Object error, StackTrace stack) {
        FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
        return false;
      },
    );
    _startupTimer = Timer(const Duration(milliseconds: 1350), () async {
      if (!mounted) return;
      if (await notifications && mounted) {
        await NotificationService.syncMonthlyHijriNotifications(promptPermission: true);
      }
      if (!mounted) return;
      final service = ref.read(appUpdateServiceProvider);
      await AppUpdateDialog.checkAndPrompt(
        contextResolver: () => rootNavigatorKey.currentContext,
        service: service,
        userInitiated: false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'جُود',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      routerConfig: appRouter,
      locale: const Locale('ar'),
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Stack(
            children: [
              child ?? const SizedBox(),
              if (widget.showSplash) const JoodSplashOverlay(),
            ],
          ),
        );
      },
    );
  }
}
