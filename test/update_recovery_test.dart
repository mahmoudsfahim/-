import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/core/services/app_update_service.dart';
import 'package:jood_flutter/core/widgets/app_update_dialog.dart';
import 'package:open_filex/open_filex.dart';

const _url = 'https://example.com/app-release.apk';

AppUpdateInfo _info({int size = 5, String? digest}) => AppUpdateInfo(
  currentVersion: '1.0.41',
  latestVersion: '1.0.43',
  tagName: 'v1.0.43',
  releaseNotes: '',
  apkDownloadUrl: _url,
  apkFileName: 'app-release.apk',
  releaseUrl: 'https://example.com',
  apkSizeBytes: size,
  apkDigest: digest,
);

class _Adapter implements HttpClientAdapter {
  final List<int> bytes;
  _Adapter(this.bytes);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }
}

class _RetryService extends AppUpdateService {
  int downloads = 0;
  int installs = 0;

  @override
  Future<String> downloadApk(
    AppUpdateInfo updateInfo, {
    required void Function(double, int, int) onProgress,
    CancelToken? cancelToken,
  }) async {
    downloads++;
    onProgress(1, 5, 5);
    return 'app-release.apk';
  }

  @override
  Future<ApkInstallOutcome> installApk(String filePath) async {
    installs++;
    if (installs == 1) throw PlatformException(code: 'OPEN_FAILED');
    return const ApkInstallOutcome(openedInstaller: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('matches the installed Flutter variant regardless of asset order', () {
    final assets = [
      for (final name in [
        'app-release.apk',
        'app-arm64-v8a-release.apk',
        'app-armeabi-v7a-release.apk',
      ])
        {'name': name, 'browser_download_url': _url},
    ];
    for (final pair in {42: 0, 2042: 1, 1042: 2}.entries) {
      expect(
        AppUpdateService.selectApkAsset(assets, buildNumber: pair.key),
        assets[pair.value],
      );
    }
    expect(
      AppUpdateService.selectApkAsset(
        assets.take(1).toList(),
        buildNumber: 2042,
      ),
      isNull,
    );
  });

  group('Android update file', () {
    late Directory dir;
    const bytes = [0x50, 0x4b, 3, 4, 5];
    final digest = 'sha256:${sha256.convert(bytes)}';

    setUp(() async => dir = await Directory.systemTemp.createTemp('jood_apk'));
    tearDown(() async => dir.delete(recursive: true));

    test(
      'rejects truncation, HTML and wrong digests before showing 100%',
      () async {
        for (final invalid in [
          bytes.take(4).toList(),
          '<html'.codeUnits,
          [0x50, 0x4b, 3, 4, 6],
        ]) {
          final service = AppUpdateService(
            dio: Dio()..httpClientAdapter = _Adapter(invalid),
            getDirectory: () async => dir,
          );
          final progress = <double>[];
          await expectLater(
            service.downloadApk(
              _info(digest: digest),
              onProgress: (p, _, __) => progress.add(p),
            ),
            throwsFormatException,
          );
          expect(progress, isNot(contains(1.0)));
          expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
        }
      },
    );

    test('cancel during verification never opens a partial APK', () async {
      final service = AppUpdateService(
        dio: Dio()..httpClientAdapter = _Adapter(bytes),
        getDirectory: () async => dir,
      );
      final token = CancelToken();
      await expectLater(
        service.downloadApk(
          _info(digest: digest),
          cancelToken: token,
          onProgress: (p, _, __) => token.cancel(),
        ),
        throwsA(isA<DioException>()),
      );
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test(
      'permission retry uses verified file and missing cache requests fresh download',
      () async {
        var granted = false;
        var opens = 0;
        final service = AppUpdateService(
          dio: Dio()..httpClientAdapter = _Adapter(bytes),
          getDirectory: () async => dir,
          requestInstallPermission: () async => granted,
          openApkFile: (_) async {
            opens++;
            return OpenResult();
          },
        );
        final progress = <double>[];
        final path = await service.downloadApk(
          _info(digest: digest),
          onProgress: (p, _, __) => progress.add(p),
        );
        expect(progress, [0.99, 1.0]);
        expect((await service.installApk(path)).permissionDenied, isTrue);
        expect(opens, 0);
        granted = true;
        expect((await service.installApk(path)).openedInstaller, isTrue);
        await File(path).delete();
        expect((await service.installApk(path)).needsDownload, isTrue);
        expect(opens, 1);
      },
    );

    test('native installer receives the saved path', () async {
      const channel = MethodChannel('com.jood.quran/update');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final file = await File(
        '${dir.path}/app-release.apk',
      ).writeAsBytes(bytes);
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'openInstaller');
        expect(call.arguments, {'path': file.path});
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final service = AppUpdateService(
        requestInstallPermission: () async => true,
      );
      expect((await service.installApk(file.path)).openedInstaller, isTrue);
    });
  });

  testWidgets(
    'installer exception offers browser and retries without downloading again',
    (tester) async {
      final service = _RetryService();
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => AppUpdateDialog(
                  updateInfo: _info(),
                  updateService: service,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تحديث الآن'));
      await tester.pumpAndSettle();
      expect(find.textContaining('اكتمل التنزيل'), findsOneWidget);
      expect(find.text('تنزيل بالمتصفح'), findsOneWidget);
      await tester.tap(find.text('إعادة فتح المثبّت'));
      await tester.pumpAndSettle();
      expect(service.downloads, 1);
      expect(service.installs, 2);
      expect(find.byType(AppUpdateDialog), findsNothing);
    },
  );
}
