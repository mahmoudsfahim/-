import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jood_flutter/core/theme/app_theme.dart';
import 'package:jood_flutter/features/jannah/data/jannah_overlay_service.dart';
import 'package:jood_flutter/features/jannah/presentation/jannah_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const overlayChannel = MethodChannel('com.jood.quran/jannah_overlay');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(overlayChannel, null);
  });

  group('JannahOverlaySizeNotifier persistence and clamping', () {
    test('defaults to 152dp, clamps min/max, persists, and sends resizeOverlay',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});

      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(overlayChannel, (call) async {
        recordedCalls.add(call);
        return true;
      });

      final notifier = JannahOverlaySizeNotifier();
      await notifier.loadSavedSize();
      expect(notifier.state, JannahOverlayService.defaultCircleSizeDp);

      await notifier.setSizeDp(80);
      expect(notifier.state, JannahOverlayService.minCircleSizeDp);

      await notifier.setSizeDp(320);
      expect(notifier.state, JannahOverlayService.maxCircleSizeDp);

      await notifier.setSizeDp(JannahOverlayService.largePresetDp);
      expect(notifier.state, JannahOverlayService.largePresetDp);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt('jannah_overlay_circle_size_dp'),
        JannahOverlayService.largePresetDp,
      );

      final resizeCalls =
          recordedCalls.where((c) => c.method == 'resizeOverlay').toList();
      expect(resizeCalls.length, 3);
      expect(
        (resizeCalls.last.arguments as Map)['sizeDp'],
        JannahOverlayService.largePresetDp,
      );
    });

    test('loads persisted circle size from SharedPreferences on restart',
        () async {
      SharedPreferences.setMockInitialValues({
        'jannah_overlay_circle_size_dp': JannahOverlayService.smallPresetDp,
      });

      final notifier = JannahOverlaySizeNotifier();
      await notifier.loadSavedSize();
      expect(notifier.state, JannahOverlayService.smallPresetDp);
    });
  });

  group('JannahScreen overlay resize controls', () {
    testWidgets('renders presets and steppers cleanly at 320px RTL without overflow',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});

      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(overlayChannel, (call) async {
        recordedCalls.add(call);
        if (call.method == 'isOverlayRunning') return true;
        return true;
      });

      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: JannahScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('حجم الدائرة'), findsOneWidget);
      expect(find.text('صغير'), findsOneWidget);
      expect(find.text('متوسط'), findsOneWidget);
      expect(find.text('كبير'), findsOneWidget);
      expect(find.text('152'), findsOneWidget);

      await tester.tap(find.text('كبير'));
      await tester.pumpAndSettle();

      expect(find.text('196'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pumpAndSettle();

      expect(find.text('178'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('jannah_overlay_circle_size_dp'), 178);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
