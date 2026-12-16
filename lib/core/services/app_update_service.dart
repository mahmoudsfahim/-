import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  noApkAsset,
  error,
}

class ReleaseNoteLine {
  final String text;
  final bool isHeading;

  const ReleaseNoteLine({
    required this.text,
    this.isHeading = false,
  });
}

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String apkFileName;
  final int? apkSizeBytes;
  final String? apkDigest;
  final String releaseUrl;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.apkFileName,
    required this.releaseUrl,
    this.apkSizeBytes,
    this.apkDigest,
  });

  String? get formattedSize {
    final bytes = apkSizeBytes;
    if (bytes == null || bytes <= 0) return null;
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} ميجابايت';
  }
}

class AppUpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final AppUpdateInfo? updateInfo;
  final String? errorMessage;

  const AppUpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.updateInfo,
    this.errorMessage,
  });
}

class ApkInstallOutcome {
  final bool openedInstaller;
  final bool permissionDenied;
  final bool needsDownload;
  final String? message;

  const ApkInstallOutcome({
    required this.openedInstaller,
    this.permissionDenied = false,
    this.needsDownload = false,
    this.message,
  });
}

typedef PackageVersionLoader = Future<String> Function();
typedef TempDirProvider = Future<Directory> Function();
typedef ApkOpener = Future<OpenResult> Function(String filePath);

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});

/// خدمة التحقق التلقائي من تحديثات تطبيق «جَوِّدْ» عبر GitHub Releases
/// وتحميل ملف APK وتثبيته مباشرة على نظام أندرويد.
class AppUpdateService {
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/mahmoudsfahim/-/releases/latest';

  final Dio _dio;
  final PackageVersionLoader _loadCurrentVersion;
  final TempDirProvider _getDirectory;
  final ApkOpener _openApkFile;
  final Future<bool> Function() _requestInstallPermission;
  final Future<int?> Function() _loadBuildNumber;

  String? _dismissedTagThisSession;

  AppUpdateService({
    Dio? dio,
    PackageVersionLoader? loadCurrentVersion,
    TempDirProvider? getDirectory,
    ApkOpener? openApkFile,
    Future<bool> Function()? requestInstallPermission,
    Future<int?> Function()? loadBuildNumber,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(minutes: 5),
                headers: const {
                  'Accept': 'application/vnd.github+json',
                  'X-GitHub-Api-Version': '2022-11-28',
                  'User-Agent': 'JawwidQuranApp',
                },
              ),
            ),
        _loadCurrentVersion = loadCurrentVersion ?? _defaultLoadCurrentVersion,
        _getDirectory = getDirectory ?? _defaultGetDirectory,
        _openApkFile = openApkFile ?? _defaultOpenApk,
        _requestInstallPermission = requestInstallPermission ?? _defaultPermission,
        _loadBuildNumber = loadBuildNumber ?? _defaultBuildNumber;

  static Future<bool> _defaultPermission() async {
    if (!Platform.isAndroid) return true;
    final permission = Permission.requestInstallPackages;
    if (await permission.isGranted) return true;
    return (await permission.request()).isGranted;
  }

  static Future<int?> _defaultBuildNumber() async {
    if (!Platform.isAndroid) return null;
    return int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
  }

  static Future<String> _defaultLoadCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  static Future<Directory> _defaultGetDirectory() async {
    try {
      return await getTemporaryDirectory();
    } catch (_) {
      return getApplicationSupportDirectory();
    }
  }

  static Future<OpenResult> _defaultOpenApk(String filePath) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        const channel = MethodChannel('com.jood.quran/update');
        final opened = await channel.invokeMethod<bool>(
          'openInstaller',
          {'path': filePath},
        );
        if (opened == true) return OpenResult(type: ResultType.done);
      } on PlatformException {
        // Some Android builds require the plugin's separate task and provider.
      } on MissingPluginException {
        // Older engines can still use the registered open_filex plugin.
      }
    }
    return OpenFilex.open(
      filePath,
      type: 'application/vnd.android.package-archive',
    );
  }

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? get dismissedTagThisSession => _dismissedTagThisSession;

  void dismissTagForSession(String tagName) {
    _dismissedTagThisSession = tagName;
  }

  /// مقارنة رقمَي إصدار (مثال: `v1.2.0` مقابل `1.0.0` أو `v1.0.10` مقابل `v1.0.9`).
  /// يُعيد قيمة موجبة إذا كان [candidate] أحدث من [current]، وصفرًا عند التساوي.
  static int compareVersions(String candidate, String current) {
    final parsedCandidate = _ParsedVersion.parse(candidate);
    final parsedCurrent = _ParsedVersion.parse(current);

    final maxLen = parsedCandidate.numbers.length > parsedCurrent.numbers.length
        ? parsedCandidate.numbers.length
        : parsedCurrent.numbers.length;

    for (int i = 0; i < maxLen; i++) {
      final a = i < parsedCandidate.numbers.length
          ? parsedCandidate.numbers[i]
          : 0;
      final b = i < parsedCurrent.numbers.length
          ? parsedCurrent.numbers[i]
          : 0;
      if (a != b) return a.compareTo(b);
    }

    // الإصدار المستقر أحدث من الإصدار التجريبي (pre-release) بنفس الرقم الأساسي
    if (parsedCandidate.preRelease.isEmpty &&
        parsedCurrent.preRelease.isNotEmpty) {
      return 1;
    }
    if (parsedCandidate.preRelease.isNotEmpty &&
        parsedCurrent.preRelease.isEmpty) {
      return -1;
    }
    return parsedCandidate.preRelease.compareTo(parsedCurrent.preRelease);
  }

  static bool isVersionNewer(String candidateTag, String currentVersion) {
    return compareVersions(candidateTag, currentVersion) > 0;
  }

  static const String defaultReleaseNotes =
      'تحسينات عامة في الأداء وإصلاح بعض الأخطاء لتجربة قراءة أفضل.';

  static final RegExp _compareUrlRe = RegExp(
    r'https?://github\.com/[^\s)]+/compare/[^\s)]+',
    caseSensitive: false,
  );
  static final RegExp _mdLinkRe = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)');
  static final RegExp _prSuffixRe = RegExp(
    r'\s+by\s+@[\w-]+\s+in\s+https?://\S+\s*$',
    caseSensitive: false,
  );
  static final RegExp _leadingBulletRe = RegExp(r'^\s*(?:[-*•]+|\d+[.)])\s+');
  static final RegExp _leadingHeadingRe = RegExp(r'^\s*#{1,6}\s+');

  /// ينقّي ملاحظات الإصدار القادمة من GitHub ويحوّلها إلى عناصر منظمة
  /// مع إزالة روابط Full Changelog وعلامات الماركداون الخام.
  static List<ReleaseNoteLine> parseReleaseNotes(String raw) {
    if (raw.trim().isEmpty) {
      return const [ReleaseNoteLine(text: defaultReleaseNotes)];
    }

    final items = <ReleaseNoteLine>[];
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;

      final lower = line.toLowerCase();
      if (lower.contains('full changelog') || _compareUrlRe.hasMatch(line)) {
        continue;
      }

      final isHeading = _leadingHeadingRe.hasMatch(line);
      if (isHeading) {
        line = line.replaceFirst(_leadingHeadingRe, '').trim();
        if (line.toLowerCase() == "what's changed") continue;
      } else {
        line = line.replaceFirst(_leadingBulletRe, '').trim();
      }

      // Clean raw markdown syntax & auto-generated PR metadata
      line = line.replaceAllMapped(_mdLinkRe, (m) => m.group(1) ?? '');
      line = line.replaceFirst(_prSuffixRe, '');
      line = line
          .replaceAll('**', '')
          .replaceAll('__', '')
          .replaceAll('`', '')
          .trim();

      if (line.isEmpty || line == '-' || line == '*' || line == '---') {
        continue;
      }

      items.add(ReleaseNoteLine(text: line, isHeading: isHeading));
    }

    if (items.isEmpty) {
      return const [ReleaseNoteLine(text: defaultReleaseNotes)];
    }
    return items;
  }

  static String cleanReleaseNotes(String raw) {
    final parsed = parseReleaseNotes(raw);
    return parsed
        .map((e) => e.isHeading ? e.text : '• ${e.text}')
        .join('\n');
  }

  static String normalizeVersion(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '0.0.0';
    return (trimmed.startsWith('v') || trimmed.startsWith('V'))
        ? trimmed.substring(1).trim()
        : trimmed;
  }

  // Flutter adds 1000 (ARM) or 2000 (ARM64) to split APK version codes.
  // Switching to the universal APK would look like a downgrade to Android.
  static Map<String, dynamic>? selectApkAsset(
    List<dynamic> assets, {
    int? buildNumber,
  }) {
    final expected = switch ((buildNumber ?? 0) ~/ 1000) {
      1 => 'app-armeabi-v7a-release.apk',
      2 => 'app-arm64-v8a-release.apk',
      _ => 'app-release.apk',
    };
    for (final item in assets) {
      if (item is! Map) continue;
      final asset = Map<String, dynamic>.from(item);
      final name = (asset['name'] ?? '').toString().trim();
      final downloadUrl = (asset['browser_download_url'] ?? '').toString().trim();
      if (!name.toLowerCase().endsWith('.apk') || downloadUrl.isEmpty) {
        continue;
      }
      if (name.toLowerCase() == expected) {
        return asset;
      }
    }
    return null;
  }

  Future<String> getInstalledVersion() async {
    try {
      final v = await _loadCurrentVersion();
      return normalizeVersion(v);
    } catch (_) {
      return '1.0.0';
    }
  }

  /// التحقق من وجود إصدار أحدث في GitHub Releases.
  Future<AppUpdateCheckResult> checkForUpdates({
    bool respectSessionDismissal = false,
  }) async {
    final currentVersion = await getInstalledVersion();

    try {
      final response = await _dio.get<dynamic>(latestReleaseApiUrl);
      final rawData = response.data;
      if (rawData is! Map) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: 'استجابة غير متوقعة من خادم التحديثات',
        );
      }

      final data = Map<String, dynamic>.from(rawData);
      if (data['draft'] == true || data['prerelease'] == true) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      final tagName = (data['tag_name'] ?? '').toString().trim();
      if (tagName.isEmpty) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      if (respectSessionDismissal && _dismissedTagThisSession == tagName) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      if (!isVersionNewer(tagName, currentVersion)) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      final assets = data['assets'] is List ? data['assets'] as List : const [];
      final apkAsset = selectApkAsset(
        assets,
        buildNumber: await _loadBuildNumber(),
      );
      if (apkAsset == null) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.noApkAsset,
          currentVersion: currentVersion,
          errorMessage: 'ملف التحديث المناسب لنسختك غير متاح بعد. حاول لاحقًا.',
        );
      }

      final apkName = (apkAsset['name'] ?? 'app-release.apk').toString().trim();
      final apkUrl =
          (apkAsset['browser_download_url'] ?? '').toString().trim();
      final rawSize = apkAsset['size'];
      final sizeBytes = rawSize is int
          ? rawSize
          : int.tryParse(rawSize?.toString() ?? '');

      return AppUpdateCheckResult(
        status: UpdateCheckStatus.updateAvailable,
        currentVersion: currentVersion,
        updateInfo: AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: normalizeVersion(tagName),
          tagName: tagName,
          releaseNotes: (data['body'] ?? '').toString().trim(),
          apkDownloadUrl: apkUrl,
          apkFileName: apkName.isEmpty ? 'app-release.apk' : apkName,
          apkSizeBytes: sizeBytes,
          apkDigest: apkAsset['digest']?.toString(),
          releaseUrl: (data['html_url'] ?? '').toString().trim(),
        ),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }
      return AppUpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: 'تعذر الاتصال بخادم التحديثات، تحقق من اتصالك بالإنترنت',
      );
    } catch (_) {
      return AppUpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: 'حدث خطأ غير متوقع أثناء البحث عن التحديثات',
      );
    }
  }

  /// تنزيل ملف APK مع بث نسبة التقدم (`0.0` إلى `1.0`).
  Future<String> downloadApk(
    AppUpdateInfo updateInfo, {
    required void Function(double progress, int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final baseDir = await _getDirectory();
    final updatesDir = Directory(p.join(baseDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    } else {
      // حذف أي ملفات APK سابقة لتوفير المساحة
      try {
        await for (final entity in updatesDir.list()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
            await entity.delete();
          }
        }
      } catch (_) {}
    }

    final safeName = p
        .basename(updateInfo.apkFileName)
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final fileName =
        safeName.toLowerCase().endsWith('.apk') ? safeName : 'app-release.apk';
    final savePath = p.join(updatesDir.path, fileName);

    final fallbackTotal = updateInfo.apkSizeBytes ?? 0;

    final partial = File('$savePath.part');
    try {
      await _dio.download(
        updateInfo.apkDownloadUrl,
        partial.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          followRedirects: true,
          maxRedirects: 8,
          headers: const {'Accept': 'application/octet-stream'},
        ),
        onReceiveProgress: (received, total) {
          final expected = fallbackTotal > 0 ? fallbackTotal : total;
          // Only signal completion once the file is closed and verified.
          final ratio = expected > 0
              ? (received / expected).clamp(0.0, 0.99)
              : 0.0;
          onProgress(ratio, received, expected);
        },
      );
      final bytes = await partial.length();
      if (bytes < 4 || (fallbackTotal > 0 && bytes != fallbackTotal)) {
        throw const FormatException('Incomplete APK');
      }
      final header = await partial.openRead(0, 4).expand((b) => b).toList();
      if (!listEquals(header, const [0x50, 0x4b, 0x03, 0x04])) {
        throw const FormatException('Expected an APK');
      }
      final digest = updateInfo.apkDigest;
      if (digest != null && digest.startsWith('sha256:')) {
        final hash = await sha256.bind(partial.openRead()).first;
        if ('sha256:$hash' != digest) {
          throw const FormatException('APK checksum mismatch');
        }
      }
      if (cancelToken?.isCancelled == true) throw cancelToken!.cancelError!;
      await partial.rename(savePath);
      onProgress(1, bytes, bytes);
      return savePath;
    } finally {
      try {
        if (await partial.exists()) await partial.delete();
      } on FileSystemException {
        // Preserve the original download or validation error.
      }
    }
  }

  /// فتح ملف APK المُنزّل لتشغيل مثبّت أندرويد مباشرة فوق النسخة الحالية.
  Future<ApkInstallOutcome> installApk(String filePath) async {
    if (!await File(filePath).exists()) {
      return const ApkInstallOutcome(
        openedInstaller: false,
        needsDownload: true,
        message: 'ملف التحديث لم يعد موجودًا. أعد تنزيله.',
      );
    }
    final allowed = await _requestInstallPermission();
    final result = allowed
        ? await _openApkFile(filePath)
        : OpenResult(type: ResultType.permissionDenied);
    switch (result.type) {
      case ResultType.done:
        return const ApkInstallOutcome(openedInstaller: true);
      case ResultType.permissionDenied:
        return const ApkInstallOutcome(
          openedInstaller: false,
          permissionDenied: true,
          message:
              'يرجى السماح بصلاحية «تثبيت التطبيقات غير المعروفة» لتطبيق جَوِّدْ ثم الضغط على إعادة المحاولة.',
        );
      case ResultType.fileNotFound:
        return const ApkInstallOutcome(
          openedInstaller: false,
          needsDownload: true,
          message: 'لم يتم العثور على ملف التحديث المحمّل.',
        );
      case ResultType.noAppToOpen:
      case ResultType.error:
        return const ApkInstallOutcome(
          openedInstaller: false,
          message: 'اكتمل التنزيل وتعذر فتح المثبّت. أعد المحاولة أو نزّل الملف بالمتصفح.',
        );
    }
  }
}

class _ParsedVersion {
  final List<int> numbers;
  final String preRelease;

  const _ParsedVersion(this.numbers, this.preRelease);

  static _ParsedVersion parse(String raw) {
    var s = AppUpdateService.normalizeVersion(raw);
    final buildIdx = s.indexOf('+');
    if (buildIdx != -1) {
      s = s.substring(0, buildIdx);
    }
    var preRelease = '';
    final dashIdx = s.indexOf('-');
    if (dashIdx != -1) {
      preRelease = s.substring(dashIdx + 1).trim();
      s = s.substring(0, dashIdx);
    }
    final parts = s.split('.').map((segment) {
      final match = RegExp(r'^\d+').firstMatch(segment.trim());
      return match != null ? int.parse(match.group(0)!) : 0;
    }).toList();
    return _ParsedVersion(parts.isEmpty ? [0] : parts, preRelease);
  }
}
