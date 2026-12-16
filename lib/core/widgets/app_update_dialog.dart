import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_update_service.dart';
import '../theme/app_colors.dart';
import 'vibrant_buttons.dart';

/// نافذة منبثقة احترافية بهوية «جَوِّدْ» (الزمردي والذهب الأندلسي)
/// لعرض التحديث المتاح وتحميل ملف APK مع مؤشر تقدم مباشر وتثبيته.
class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final AppUpdateService updateService;

  const AppUpdateDialog({
    super.key,
    required this.updateInfo,
    required this.updateService,
  });

  static bool _isCheckInFlight = false;
  static bool _isDialogOpen = false;

  /// فحص التحديثات وإظهار النافذة عند توفر إصدار أحدث.
  /// عند الفحص التلقائي عند بدء التشغيل يكون صامتًا إذا كان التطبيق محدثًا أو تعذر الاتصال.
  static Future<void> checkAndPrompt({
    required BuildContext? Function() contextResolver,
    required AppUpdateService service,
    bool userInitiated = false,
    VoidCallback? onCheckFinished,
  }) async {
    if (_isCheckInFlight || _isDialogOpen) {
      onCheckFinished?.call();
      return;
    }
    if (!userInitiated && !service.isSupportedPlatform) {
      onCheckFinished?.call();
      return;
    }

    _isCheckInFlight = true;
    bool notifiedFinished = false;
    void finishCheck() {
      if (!notifiedFinished) {
        notifiedFinished = true;
        onCheckFinished?.call();
      }
    }

    try {
      final result = await service.checkForUpdates(
        respectSessionDismissal: !userInitiated,
      );
      finishCheck();
      final ctx = contextResolver();
      if (ctx == null || !ctx.mounted) return;

      switch (result.status) {
        case UpdateCheckStatus.updateAvailable:
          final info = result.updateInfo;
          if (info == null) return;
          _isDialogOpen = true;
          try {
            final dismissed = await showDialog<bool>(
              context: ctx,
              barrierDismissible: false,
              builder: (_) => AppUpdateDialog(
                updateInfo: info,
                updateService: service,
              ),
            );
            if (dismissed == true) {
              service.dismissTagForSession(info.tagName);
            }
          } finally {
            _isDialogOpen = false;
          }
          break;
        case UpdateCheckStatus.upToDate:
          if (userInitiated) {
            _showSnackBar(
              ctx,
              'أنت تستخدم أحدث إصدار بالفعل (v${result.currentVersion})',
              isSuccess: true,
            );
          }
          break;
        case UpdateCheckStatus.noApkAsset:
        case UpdateCheckStatus.error:
          if (userInitiated) {
            _showSnackBar(
              ctx,
              result.errorMessage ??
                  'تعذر التحقق من التحديثات حالياً، حاول لاحقاً',
              isSuccess: false,
            );
          }
          break;
      }
    } finally {
      finishCheck();
      _isCheckInFlight = false;
    }
  }

  static void _showSnackBar(
    BuildContext context,
    String message, {
    required bool isSuccess,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor:
            isSuccess ? AppColors.deepEmerald : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', color: Colors.white),
        ),
      ),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

enum _DialogPhase { prompt, downloading, readyToInstall, failed }

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  _DialogPhase _phase = _DialogPhase.prompt;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;
  String? _errorMessage;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  String _formatMb(int bytes) {
    return (bytes / (1024 * 1024)).toStringAsFixed(1);
  }

  Future<void> _startDownloadAndInstall() async {
    HapticFeedback.lightImpact();
    _cancelToken?.cancel();
    final token = CancelToken();
    _cancelToken = token;

    setState(() {
      _phase = _DialogPhase.downloading;
      _downloadedFilePath = null;
      _progress = 0.0;
      _receivedBytes = 0;
      _totalBytes = widget.updateInfo.apkSizeBytes ?? 0;
      _errorMessage = null;
    });

    try {
      final path = await widget.updateService.downloadApk(
        widget.updateInfo,
        cancelToken: token,
        onProgress: (progress, received, total) {
          if (!mounted || token.isCancelled) return;
          setState(() {
            _progress = progress;
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      if (token.isCancelled) {
        setState(() => _phase = _DialogPhase.prompt);
        return;
      }
      _downloadedFilePath = path;
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        setState(() => _phase = _DialogPhase.prompt);
      } else if (e.error is FileSystemException) {
        _fail('تعذر حفظ التحديث. تحقق من المساحة المتاحة على الجهاز.');
      } else {
        _fail('تعذر تنزيل التحديث. تحقق من الاتصال أو نزّل الملف بالمتصفح.');
      }
      return;
    } on FileSystemException {
      _fail('تعذر حفظ التحديث. تحقق من المساحة المتاحة على الجهاز.');
      return;
    } on FormatException {
      _fail('ملف التحديث غير مكتمل أو لا يطابق الإصدار. أعد التنزيل.');
      return;
    } catch (_) {
      _fail('تعذر تجهيز ملف التحديث. جرّب التنزيل بالمتصفح.');
      return;
    }

    await _openDownloadedApk(_downloadedFilePath!);
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _phase = _DialogPhase.failed;
      _errorMessage = message;
    });
  }

  Future<void> _openDownloadedApk(String path) async {
    if (_phase == _DialogPhase.readyToInstall) return;
    setState(() {
      _phase = _DialogPhase.readyToInstall;
      _progress = 1.0;
    });
    try {
      final outcome = await widget.updateService.installApk(path);
      if (!mounted) return;
      if (outcome.openedInstaller) {
        Navigator.of(context).pop(false);
      } else {
        if (outcome.needsDownload) _downloadedFilePath = null;
        _fail(outcome.message ?? 'تعذر تشغيل مثبّت أندرويد.');
      }
    } catch (_) {
      _fail('اكتمل التنزيل وتعذر فتح المثبّت. تحقق من إذن تثبيت التطبيقات لجَوِّدْ ثم أعد المحاولة.');
    }
  }

  Future<void> _downloadInBrowser() async {
    final url = Uri.tryParse(widget.updateInfo.apkDownloadUrl);
    try {
      if (url != null && url.scheme == 'https' &&
          await launchUrl(url, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Keep the dialog available if there is no browser.
    }
    _fail('تعذر فتح المتصفح. أعد المحاولة من هنا.');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final info = widget.updateInfo;
    final percent = (_progress * 100).clamp(0, 100).round();

    return PopScope(
      canPop: _phase != _DialogPhase.downloading,
      child: AlertDialog(
        backgroundColor:
            isDark ? AppColors.surfaceDark : AppColors.creamPaper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: AppColors.accentGold.withValues(alpha: isDark ? 0.35 : 0.45),
            width: 1.2,
          ),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: AppColors.vibrantEmeraldGradient,
                borderRadius: BorderRadius.circular(14),
                boxShadow: AppColors.emeraldGlowShadow(intensity: 0.7),
                border: Border.all(
                  color: AppColors.accentGold.withValues(alpha: 0.65),
                  width: 1.2,
                ),
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: AppColors.accentGoldLight,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'تحديث جديد متاح',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: AppColors.adaptiveHeading(isDark),
                    ),
                  ),
                  Text(
                    'إصدار ${info.tagName} لتطبيق «جَوِّدْ»',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.adaptiveSecondaryText(isDark),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // مقارنة الإصدارين والحجم
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.bgDarkSlate
                        : AppColors.surfaceWarmLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.accentGold.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: 4,
                        children: [
                          _VersionBadge(
                            label: 'الحالي v${info.currentVersion}',
                            isGold: false,
                            isDark: isDark,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: AppColors.accentGold,
                            ),
                          ),
                          _VersionBadge(
                            label: 'الجديد ${info.tagName}',
                            isGold: true,
                            isDark: isDark,
                          ),
                        ],
                      ),
                      if (info.formattedSize != null)
                        Text(
                          info.formattedSize!,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.adaptiveSecondaryText(isDark),
                          ),
                        ),
                    ],
                  ),
                ),

                if (_phase == _DialogPhase.prompt) ...[
                  const SizedBox(height: 12),
                  Text(
                    'ما الجديد في هذا التحديث:',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.adaptivePrimaryText(isDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final noteLines =
                          AppUpdateService.parseReleaseNotes(info.releaseNotes);
                      return Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 165),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.adaptiveBorder(isDark),
                          ),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: noteLines.map((item) {
                                if (item.isHeading) {
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                                    child: Text(
                                      item.text,
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? AppColors.gold
                                            : AppColors.emerald,
                                      ),
                                    ),
                                  );
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 7, left: 8),
                                        child: Container(
                                          width: 5.5,
                                          height: 5.5,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.gold,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          item.text,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            height: 1.55,
                                            color: AppColors.adaptivePrimaryText(isDark),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],

                if (_phase == _DialogPhase.downloading ||
                    _phase == _DialogPhase.readyToInstall) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(
                        _phase == _DialogPhase.readyToInstall
                            ? 'جاري فتح مثبّت التحديث...'
                            : 'جاري تنزيل التحديث...',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.adaptiveHeading(isDark),
                        ),
                      )),
                      Text(
                        '$percent%',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentGold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: (_totalBytes > 0 || _phase == _DialogPhase.readyToInstall)
                          ? _progress
                          : null,
                      minHeight: 10,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.1)
                          : AppColors.borderWarmLight.withValues(alpha: 0.55),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.vibrantGoldStart,
                      ),
                    ),
                  ),
                  if (_totalBytes > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)} ميجابايت',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: AppColors.adaptiveSecondaryText(isDark),
                      ),
                    ),
                  ],
                ],

                if (_phase == _DialogPhase.failed &&
                    _errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.errorRed.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.errorRed.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.errorRed,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: _buildActions(isDark),
      ),
    );
  }

  List<Widget> _buildActions(bool isDark) {
    if (_phase == _DialogPhase.downloading) {
      return [
        TextButton(
          onPressed: () {
            _cancelToken?.cancel();
          },
          child: Text(
            'إلغاء التنزيل',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              color: AppColors.adaptiveSecondaryText(isDark),
            ),
          ),
        ),
      ];
    }

    if (_phase == _DialogPhase.readyToInstall) return const [];

    if (_phase == _DialogPhase.failed) {
      return [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'إغلاق',
            style: TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.adaptiveSecondaryText(isDark),
            ),
          ),
        ),
        TextButton(
          onPressed: _downloadInBrowser,
          child: const Text('تنزيل بالمتصفح'),
        ),
        VibrantGradientButton.emerald(
          label: _downloadedFilePath != null ? 'إعادة فتح المثبّت' : 'إعادة المحاولة',
          icon: Icons.refresh_rounded,
          onPressed: _downloadedFilePath != null
              ? () => _openDownloadedApk(_downloadedFilePath!)
              : _startDownloadAndInstall,
        ),
      ];
    }

    return [
      TextButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pop(true);
        },
        child: Text(
          'لاحقاً',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w700,
            color: AppColors.adaptiveSecondaryText(isDark),
          ),
        ),
      ),
      VibrantGradientButton.emerald(
        label: 'تحديث الآن',
        icon: Icons.download_rounded,
        onPressed: _startDownloadAndInstall,
      ),
    ];
  }
}

class _VersionBadge extends StatelessWidget {
  final String label;
  final bool isGold;
  final bool isDark;

  const _VersionBadge({
    required this.label,
    required this.isGold,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: isGold ? AppColors.vibrantGoldGradient : null,
        color: isGold
            ? null
            : (isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isGold
              ? AppColors.primaryDeepEmerald
              : AppColors.adaptivePrimaryText(isDark),
        ),
      ),
    );
  }
}
