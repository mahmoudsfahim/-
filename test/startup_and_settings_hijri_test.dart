import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/core/widgets/brand_logo.dart';
import 'package:jood_flutter/core/widgets/jood_splash_overlay.dart';
import 'package:jood_flutter/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('JoodSplashOverlay hides redundant "جُود" text while BrandLogo renders "جُود" with unclipped Amiri height', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Stack(
          children: [
            Scaffold(
              body: Center(
                child: BrandLogo(
                  size: 32,
                  showTagline: true,
                  isCentered: true,
                ),
              ),
            ),
            JoodSplashOverlay(
              holdDuration: Duration(milliseconds: 200),
              fadeDuration: Duration(milliseconds: 150),
            ),
          ],
        ),
      ),
    );

    final brandTexts = tester.widgetList<Text>(find.text('جُود')).toList();
    expect(brandTexts.length, 1);
    expect(brandTexts.first.style?.fontFamily, 'Amiri');
    expect((brandTexts.first.style?.height ?? 1.0), greaterThanOrEqualTo(1.4));

    final splashImageFinder = find.descendant(
      of: find.byType(JoodSplashOverlay),
      matching: find.byType(Image),
    );
    expect(splashImageFinder, findsOneWidget);
    expect(tester.widget<Image>(splashImageFinder).width, 168);

    expect(
      find.descendant(
        of: find.byType(JoodSplashOverlay),
        matching: find.text('جُود'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(JoodSplashOverlay),
        matching: find.text('منصة إتقان القرآن وأحكام التجويد'),
      ),
      findsOneWidget,
    );

    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen removes Rajab rows and keeps Hijri day offset controls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('تعديل التاريخ الهجري (أم القرى)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('تعديل التاريخ الهجري (أم القرى)'), findsOneWidget);
    expect(find.text('-2 يوم'), findsOneWidget);
    expect(find.text('-1 يوم'), findsOneWidget);
    expect(find.text('تلقائي (0)'), findsOneWidget);
    expect(find.text('+1 يوم'), findsOneWidget);
    expect(find.text('+2 يوم'), findsOneWidget);

    expect(find.text('تنبيه دخول شهر رجب (الأشهر الحرم)'), findsNothing);
    expect(find.text('تجربة إشعار شهر رجب'), findsNothing);
  });
}
