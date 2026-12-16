import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/core/services/app_update_service.dart';
import 'package:jood_flutter/core/theme/app_theme.dart';
import 'package:jood_flutter/features/settings/presentation/settings_screen.dart';

typedef _MockHandler = ResponseBody Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  final _MockHandler handler;

  _FakeHttpClientAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }
}

void main() {
  group('AppUpdateService Version & Asset Helpers', () {
    test('compares semantic versions accurately across tags and pre-releases', () {
      expect(AppUpdateService.isVersionNewer('v1.2.0', '1.0.0'), isTrue);
      expect(AppUpdateService.isVersionNewer('v1.0.10', '1.0.9'), isTrue);
      expect(AppUpdateService.isVersionNewer('v1.1.0', 'v1.1.0-beta'), isTrue);
      expect(AppUpdateService.isVersionNewer('v1.0.0', '1.0.0'), isFalse);
      expect(AppUpdateService.isVersionNewer('v0.9.9', '1.0.0'), isFalse);
      expect(AppUpdateService.isVersionNewer('v1.1.0+15', '1.1.0'), isFalse);
      expect(AppUpdateService.isVersionNewer('v1.1.1+2', '1.1.0+9'), isTrue);
    });

    test('selects app-release.apk preferentially among GitHub release assets', () {
      final selected = AppUpdateService.selectApkAsset([
        {
          'name': 'release-notes.txt',
          'browser_download_url': 'https://example.com/notes.txt',
        },
        {
          'name': 'jood-arm64.apk',
          'browser_download_url': 'https://example.com/jood-arm64.apk',
        },
        {
          'name': 'app-release.apk',
          'browser_download_url': 'https://example.com/app-release.apk',
          'size': 123456,
        },
      ]);

      expect(selected, isNotNull);
      expect(selected!['name'], 'app-release.apk');
      expect(
        selected['browser_download_url'],
        'https://example.com/app-release.apk',
      );
    });
    test('cleans Full Changelog links and raw markdown from GitHub release notes', () {
      const raw = '''
## What's Changed
## إضافات جديدة
- **التقويم الهجري** (أم القرى) في الشاشة الرئيسية
* تنبيه دخول `1 رجب` المبارك by @mahmoudsfahim in https://github.com/mahmoudsfahim/-/pull/12

**Full Changelog**: https://github.com/mahmoudsfahim/-/compare/v1.0.12...v1.0.13
''';
      final parsed = AppUpdateService.parseReleaseNotes(raw);
      expect(parsed.any((e) => e.text.contains('Full Changelog')), isFalse);
      expect(parsed.any((e) => e.text.contains('github.com')), isFalse);
      expect(parsed.any((e) => e.text.contains('**')), isFalse);
      expect(parsed.any((e) => e.text.contains('`')), isFalse);
      expect(parsed.first.isHeading, isTrue);
      expect(parsed.first.text, 'إضافات جديدة');
      expect(parsed.length, 3);
    });

    test('returns default Arabic message when release notes are empty or only Full Changelog', () {
      const onlyLink = '**Full Changelog**: https://github.com/mahmoudsfahim/-/compare/v1.0.9...v1.0.10';
      final parsed1 = AppUpdateService.parseReleaseNotes(onlyLink);
      final parsed2 = AppUpdateService.parseReleaseNotes('   ');
      expect(parsed1.length, 1);
      expect(parsed1.first.text, AppUpdateService.defaultReleaseNotes);
      expect(parsed2.length, 1);
      expect(parsed2.first.text, AppUpdateService.defaultReleaseNotes);
    });
  });

  group('AppUpdateService Check, Download & Install Flow', () {
    test('detects newer GitHub release and downloads/installs APK', () async {
      final tempDir = await Directory.systemTemp.createTemp('jood_update_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final fakePayload = Uint8List.fromList(List<int>.generate(1024, (i) => i % 256));
      fakePayload.setAll(0, [0x50, 0x4b, 3, 4]);
      String? openedPath;

      final dio = Dio();
      dio.httpClientAdapter = _FakeHttpClientAdapter((options) {
        if (options.uri.toString() == AppUpdateService.latestReleaseApiUrl) {
          return ResponseBody.fromString(
            jsonEncode({
              'tag_name': 'v1.2.0',
              'body': 'تحسينات الأداء والتجاوب مع الأجهزة اللوحية.',
              'html_url': 'https://github.com/mahmoudsfahim/-/releases/tag/v1.2.0',
              'draft': false,
              'prerelease': false,
              'assets': [
                {
                  'name': 'app-release.apk',
                  'browser_download_url':
                      'https://github.com/mahmoudsfahim/-/releases/download/v1.2.0/app-release.apk',
                  'size': fakePayload.length,
                },
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }

        return ResponseBody.fromBytes(
          fakePayload,
          200,
          headers: {
            Headers.contentLengthHeader: [fakePayload.length.toString()],
            Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          },
        );
      });

      final service = AppUpdateService(
        dio: dio,
        loadCurrentVersion: () async => '1.0.0',
        getDirectory: () async => tempDir,
        openApkFile: (path) async {
          openedPath = path;
          return OpenResult(type: ResultType.done, message: 'done');
        },
      );

      final check = await service.checkForUpdates();
      expect(check.status, UpdateCheckStatus.updateAvailable);
      expect(check.updateInfo, isNotNull);
      expect(check.updateInfo!.tagName, 'v1.2.0');
      expect(check.updateInfo!.latestVersion, '1.2.0');

      final progressPoints = <double>[];
      final apkPath = await service.downloadApk(
        check.updateInfo!,
        onProgress: (progress, _, __) => progressPoints.add(progress),
      );
      expect(File(apkPath).existsSync(), isTrue);
      expect(progressPoints.isNotEmpty, isTrue);
      expect(progressPoints.last, 1.0);

      final installOutcome = await service.installApk(apkPath);
      expect(installOutcome.openedInstaller, isTrue);
      expect(openedPath, apkPath);

      // Respects session dismissal when requested
      service.dismissTagForSession('v1.2.0');
      final dismissedCheck = await service.checkForUpdates(
        respectSessionDismissal: true,
      );
      expect(dismissedCheck.status, UpdateCheckStatus.upToDate);
    });

    test('treats HTTP 404 (no releases yet) gracefully as upToDate', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeHttpClientAdapter((_) {
        return ResponseBody.fromString(
          '{"message":"Not Found"}',
          404,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });

      final service = AppUpdateService(
        dio: dio,
        loadCurrentVersion: () async => '1.0.0',
      );

      final check = await service.checkForUpdates();
      expect(check.status, UpdateCheckStatus.upToDate);
    });
  });

  group('Settings Screen Update UI & Dialog', () {
    testWidgets('tapping التحقق من التحديثات shows dialog, downloads, and installs APK',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      late Directory tempDir;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('jood_ui_update_');
      });
      addTearDown(() async {
        await tester.runAsync(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      });
      final fakeApkBytes = Uint8List.fromList(List<int>.filled(512, 7))
        ..setAll(0, [0x50, 0x4b, 3, 4]);
      String? installedApkPath;

      final dio = Dio();
      dio.httpClientAdapter = _FakeHttpClientAdapter((options) {
        if (options.uri.toString() == AppUpdateService.latestReleaseApiUrl) {
          return ResponseBody.fromString(
            jsonEncode({
              'tag_name': 'v1.3.0',
              'body': '- تحديث تلقائي من داخل التطبيق',
              'html_url': 'https://github.com/mahmoudsfahim/-/releases/tag/v1.3.0',
              'assets': [
                {
                  'name': 'app-release.apk',
                  'browser_download_url': 'https://example.com/app-release.apk',
                  'size': fakeApkBytes.length,
                },
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }

        return ResponseBody.fromBytes(
          fakeApkBytes,
          200,
          headers: {
            Headers.contentLengthHeader: [fakeApkBytes.length.toString()],
          },
        );
      });

      final mockService = AppUpdateService(
        dio: dio,
        loadCurrentVersion: () async => '1.0.0',
        getDirectory: () async => tempDir,
        openApkFile: (path) async {
          installedApkPath = path;
          return OpenResult(type: ResultType.done, message: 'ok');
        },
      );

      final seededData = QuranDataNotifier.seeded(
        const QuranDataState(isLoaded: true),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranDataProvider.overrideWith((_) => seededData),
            appUpdateServiceProvider.overrideWithValue(mockService),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final checkTile = find.text('التحقق من التحديثات');
      for (int i = 0; i < 6; i++) {
        if (checkTile.evaluate().isNotEmpty) {
          final rect = tester.getRect(checkTile);
          if (rect.top >= 60 && rect.bottom <= 560) break;
        }
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.ensureVisible(checkTile);
      await tester.pump(const Duration(milliseconds: 100));
      expect(checkTile, findsOneWidget);

      await tester.tap(checkTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('تحديث جديد متاح'), findsOneWidget);
      expect(find.text('تحديث الآن'), findsOneWidget);
      expect(find.text('لاحقاً'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('تحديث الآن'));
        for (int i = 0; i < 30; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          if (installedApkPath != null) break;
        }
      });
      await tester.pump(const Duration(milliseconds: 400));

      expect(installedApkPath, isNotNull);
      expect(find.text('تحديث جديد متاح'), findsNothing);
    });
  });
}
