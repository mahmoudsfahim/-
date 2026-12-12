import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/features/home/presentation/home_screen.dart';
import 'package:jood_flutter/features/home/presentation/widgets/daily_wird_progress_badge.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyQuranNotifier extends StateNotifier<QuranDataState> implements QuranDataNotifier {
  _EmptyQuranNotifier() : super(const QuranDataState(isLoaded: true));

  @override
  Future<void> loadAll() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cairoLoader = FontLoader('Cairo');
    cairoLoader.addFont(
      Future.value(ByteData.sublistView(File('assets/fonts/Cairo.ttf').readAsBytesSync())),
    );
    await cairoLoader.load();
    final amiriLoader = FontLoader('Amiri');
    amiriLoader.addFont(
      Future.value(ByteData.sublistView(File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync())),
    );
    await amiriLoader.load();
  });

  testWidgets('DailyWirdProgressBadge renders circular progress ring and golden glow at 100%', (tester) async {
    int taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DailyWirdProgressBadge(
                  progress: 0.5,
                  onTap: () => taps++,
                ),
                DailyWirdProgressBadge(
                  progress: 1.0,
                  onTap: () => taps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DailyWirdProgressBadge), findsNWidgets(2));
    expect(find.text('ج'), findsNWidgets(2));

    final containers = tester.widgetList<Container>(find.descendant(
      of: find.byType(DailyWirdProgressBadge),
      matching: find.byType(Container),
    )).toList();

    final completedBox = containers.last.decoration as BoxDecoration;
    expect(completedBox.shape, BoxShape.circle);
    expect(completedBox.boxShadow?.first.color, const Color(0xFFE6C15A).withValues(alpha: 0.35));

    await tester.tap(find.byType(DailyWirdProgressBadge).first);
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('HomeScreen header centers "جَوِّدْ" above subtitle with DailyWirdProgressBadge and summary modal', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          quranDataProvider.overrideWith((ref) => _EmptyQuranNotifier()),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DailyWirdProgressBadge), findsOneWidget);
    expect(find.text('جَوِّدْ'), findsOneWidget);
    expect(find.text('منصة إتقان القرآن وأحكام التجويد'), findsOneWidget);

    final titleCenter = tester.getCenter(find.text('جَوِّدْ'));
    final subtitleCenter = tester.getCenter(find.text('منصة إتقان القرآن وأحكام التجويد'));
    expect(titleCenter.dy, lessThan(subtitleCenter.dy));
    expect(tester.takeException(), isNull);

    // Tapping circular badge opens quick summary sheet
    await tester.tap(find.byType(DailyWirdProgressBadge));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('ملخص ورد اليوم'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('صفحات اليوم'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('السلسلة الحالية'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('متابعة التلاوة'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('التسبيح العائم'),
      ),
      findsOneWidget,
    );

    // Verify 320px narrow width stays overflow-free
    Navigator.of(tester.element(find.text('ملخص ورد اليوم'))).pop();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(find.text('جَوِّدْ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
