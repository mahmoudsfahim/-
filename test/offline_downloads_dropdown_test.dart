import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/core/services/audio_download_service.dart';
import 'package:jood_flutter/core/theme/app_theme.dart';
import 'package:jood_flutter/features/audio/domain/models/reciter.dart';
import 'package:jood_flutter/features/audio/presentation/offline_downloads_screen.dart';
import 'package:jood_flutter/features/quran/domain/models/surah.dart';

class _FakeAudioDownloadService extends AudioDownloadService {
  @override
  Future<bool> isSurahDownloaded(
    String reciterId,
    int surahNumber,
    int totalAyahs,
  ) async {
    return false;
  }

  @override
  Future<double> getTotalAudioStorageMb() async => 0.0;
}

void main() {
  testWidgets(
      'OfflineDownloadsScreen reciter dropdown avoids RTL icon overlap in closed and open states',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'setting_reciter_id': 'afasy',
    });

    final reciters = <Reciter>[
      const Reciter(
        id: 'afasy',
        name: 'الشيخ مشاري بن راشد العفاسي',
        style: 'مرتل',
        riwayah: 'حفص عن عاصم',
        audioIdentifier: 'Alafasy_128kbps',
        sourceName: 'EveryAyah',
        bio: '',
      ),
      const Reciter(
        id: 'husary',
        name: 'الشيخ محمود خليل الحصري (المعلم)',
        style: 'مرتل',
        riwayah: 'حفص عن عاصم',
        audioIdentifier: 'Husary_128kbps',
        sourceName: 'EveryAyah',
        bio: '',
      ),
    ];

    final surahs = <Surah>[
      const Surah(
        number: 1,
        name: 'الفاتحة',
        transliteration: 'Al-Fatihah',
        englishName: 'The Opener',
        numberOfAyahs: 7,
        revelationType: 'مكية',
        juzNumber: 1,
        pageNumber: 1,
        bismillahPre: false,
      ),
    ];

    final seededData = QuranDataNotifier.seeded(
      QuranDataState(
        isLoaded: true,
        reciters: reciters,
        surahs: surahs,
      ),
    );

    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          quranDataProvider.overrideWith((_) => seededData),
          audioDownloadServiceProvider
              .overrideWithValue(_FakeAudioDownloadService()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const OfflineDownloadsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Closed state checks: golden reciter icon on the right must not overlap text on the left of it
    final iconFinder = find.byIcon(Icons.record_voice_over_outlined);
    final selectedTextFinder = find.text('الشيخ مشاري بن راشد العفاسي');
    expect(iconFinder, findsOneWidget);
    expect(selectedTextFinder, findsOneWidget);

    final iconRect = tester.getRect(iconFinder);
    final textRect = tester.getRect(selectedTextFinder);

    // In RTL, reciter icon sits to the right of the text with >= 8px gap
    expect(iconRect.left, greaterThanOrEqualTo(textRect.right + 8.0));

    // Open the dropdown menu
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    final husaryFinder = find.text('الشيخ محمود خليل الحصري (المعلم)').last;
    expect(husaryFinder, findsOneWidget);

    // Verify menu item icon does not overlap menu item text in RTL
    final menuIcons = tester.widgetList<Icon>(iconFinder).length;
    expect(menuIcons, greaterThanOrEqualTo(2));

    final lastIconRect = tester.getRect(iconFinder.last);
    final husaryRect = tester.getRect(husaryFinder);
    expect(lastIconRect.left, greaterThanOrEqualTo(husaryRect.right + 8.0));

    // Select another reciter cleanly
    await tester.tap(husaryFinder);
    await tester.pumpAndSettle();

    expect(find.text('الشيخ محمود خليل الحصري (المعلم)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
