import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/data/quran_data_provider.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/services/audio_player_service.dart' as audio show RepeatMode;
import '../../../../core/theme/app_colors.dart';
import '../../../settings/presentation/settings_screen.dart';
import 'mushaf_wahy_widgets.dart';
import 'surah_download_dialog.dart';

/// State provider for controlling whether the Mushaf Audio Bar is expanded or compact.
final mushafAudioExpandedProvider = StateProvider<bool>((ref) => false);

/// Session-persisted drag positions (null = default docked position) so the user
/// can freely drag the audio player anywhere without covering ayahs.
final mushafAudioOffsetProvider = StateProvider<Offset?>((ref) => null);
final mushafMiniPillOffsetProvider = StateProvider<Offset?>((ref) => null);

class MushafAudioBar extends ConsumerWidget {
  final MushafPaperPalette? palette;
  final EdgeInsetsGeometry margin;
  final bool showDragHandle;

  const MushafAudioBar({
    super.key,
    this.palette,
    this.margin = const EdgeInsets.symmetric(horizontal: 12),
    this.showDragHandle = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioState = ref.watch(quranAudioProvider);
    final isExpanded = ref.watch(mushafAudioExpandedProvider);
    final audioNotifier = ref.read(quranAudioProvider.notifier);
    final isDark = palette?.isDark ?? (Theme.of(context).brightness == Brightness.dark);

    if (audioState.currentAyah == null) {
      return const SizedBox.shrink();
    }

    final currentAyah = audioState.currentAyah!;
    final reciterName = audioState.reciter?.name ?? 'القارئ المعتمد';
    final cardBg = palette?.surfaceBg ?? (isDark ? const Color(0xFF1B2B24) : Colors.white);
    final cardBorder = palette?.surfaceBorder ?? AppColors.gold.withValues(alpha: 0.55);

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          margin: margin,
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: isExpanded ? 10 : 6,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cardBorder, width: 1.25),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDragHandle)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Container(
                    width: 34,
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: (palette?.ornamentColor ?? AppColors.gold)
                          .withValues(alpha: isDark ? 0.55 : 0.45),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              isExpanded
                  ? _buildExpandedControls(
                      context,
                      ref,
                      audioState,
                      audioNotifier,
                      currentAyah,
                      reciterName,
                      isDark,
                    )
                  : _buildMiniPlayer(
                      context,
                      ref,
                      audioState,
                      audioNotifier,
                      currentAyah,
                      reciterName,
                      isDark,
                    ),
            ],
          ),
        ),
      ),
    );
  }

  String _scopeLabel(AudioPlaybackScope scope) {
    switch (scope) {
      case AudioPlaybackScope.singleAyah:
        return 'هذه الآية فقط';
      case AudioPlaybackScope.surahFromAyah:
        return 'استكمال السورة';
      case AudioPlaybackScope.fullSurah:
        return 'السورة كاملة';
      case AudioPlaybackScope.page:
        return 'تلاوة الصفحة';
    }
  }

  /// Subtle compact "من البداية" restart chip shown when playing past Ayah 1.
  Widget _buildRestartSurahChip({
    required QuranAudioNotifier audioNotifier,
    required bool isDark,
  }) {
    final bg = AppColors.gold.withValues(alpha: isDark ? 0.16 : 0.12);
    final border = AppColors.gold.withValues(alpha: 0.45);
    final fg = palette?.accentColor ?? (isDark ? AppColors.goldLight : AppColors.deepEmerald);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticFeedback.lightImpact();
          audioNotifier.restartCurrentSurah();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.replay_rounded, size: 12, color: fg),
              const SizedBox(width: 3),
              Text(
                'من البداية',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact Mini Player (نحيف ومضغوط للقراءة دون حجب المصحف)
  Widget _buildMiniPlayer(
    BuildContext context,
    WidgetRef ref,
    QuranAudioState audioState,
    QuranAudioNotifier audioNotifier,
    dynamic currentAyah,
    String reciterName,
    bool isDark,
  ) {
    return Row(
      children: [
        // Reciter name & Ayah details (wide layout ensuring full reciter name visibility without truncation)
        Expanded(
          child: InkWell(
            onTap: () => _showReciterSheet(context, ref),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person, size: 14, color: AppColors.gold),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          reciterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 16, color: AppColors.gold),
                    ],
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'سورة ${currentAyah.surahName} • آية ${currentAyah.numberInSurah}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: palette?.textColor ?? (isDark ? Colors.white70 : Colors.black87),
                          ),
                        ),
                      ),
                      if (currentAyah.numberInSurah > 1) ...[
                        const SizedBox(width: 6),
                        _buildRestartSurahChip(
                          audioNotifier: audioNotifier,
                          isDark: isDark,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),

        // Play/Pause button with spinner
        audioState.isLoading
            ? const SizedBox(
                width: 32,
                height: 32,
                child: Padding(
                  padding: EdgeInsets.all(6.0),
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.gold),
                ),
              )
            : IconButton(
                iconSize: 28,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                color: audioState.errorMessage != null
                    ? AppColors.errorRed
                    : (palette?.accentColor ?? AppColors.adaptiveHeading(isDark)),
                icon: Icon(
                  audioState.errorMessage != null
                      ? Icons.refresh
                      : (audioState.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
                ),
                tooltip: audioState.errorMessage ?? (audioState.isPlaying ? 'إيقاف مؤقت' : 'تشغيل'),
                onPressed: () {
                  if (audioState.errorMessage != null) {
                    audioNotifier.playAyah(currentAyah);
                  } else {
                    audioNotifier.togglePlayPause();
                  }
                },
              ),

        const SizedBox(width: 4),

        // Playback Modes Sheet Button (4 modes)
        IconButton(
          icon: const Icon(Icons.playlist_play_rounded, size: 22, color: AppColors.gold),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          tooltip: 'خيارات الاستماع والتلاوة',
          onPressed: () {
            showQuranPlaybackModesSheet(
              context,
              targetAyah: currentAyah,
              palette: palette,
            );
          },
        ),

        const SizedBox(width: 2),

        // Expand Button (arrow up)
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_up, size: 22, color: AppColors.gold),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          tooltip: 'توسيع عناصر التحكم',
          onPressed: () {
            ref.read(mushafAudioExpandedProvider.notifier).state = true;
          },
        ),

        const SizedBox(width: 2),

        // Close Button (X) to dismiss completely
        IconButton(
          icon: Icon(Icons.close_rounded, size: 18, color: palette?.subtleText ?? (isDark ? Colors.white70 : Colors.black54)),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          tooltip: 'إغلاق المشغل',
          onPressed: () => audioNotifier.stop(),
        ),
      ],
    );
  }

  /// Full Expanded Controls Mode
  Widget _buildExpandedControls(
    BuildContext context,
    WidgetRef ref,
    QuranAudioState audioState,
    QuranAudioNotifier audioNotifier,
    dynamic currentAyah,
    String reciterName,
    bool isDark,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Row: Reciter & Ayah details + Download + Minimize + Close
        Row(
          children: [
            // Reciter picker button
            Flexible(
              flex: 4,
              child: InkWell(
                onTap: () => _showReciterSheet(context, ref),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person, size: 14, color: AppColors.gold),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          reciterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 16, color: AppColors.gold),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Surah & Ayah
            Flexible(
              flex: 5,
              child: Text(
                'سورة ${currentAyah.surahName} • آية ${currentAyah.numberInSurah}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: palette?.textColor ?? (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Playback Modes button (4 modes)
            IconButton(
              icon: const Icon(Icons.playlist_play_rounded, size: 21, color: AppColors.gold),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'خيارات الاستماع والتلاوة',
              onPressed: () {
                showQuranPlaybackModesSheet(
                  context,
                  targetAyah: currentAyah,
                  palette: palette,
                );
              },
            ),
            const SizedBox(width: 2),

            // Download for offline button
            IconButton(
              icon: const Icon(Icons.download_for_offline_outlined, size: 20, color: AppColors.gold),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'تحميل السورة بدون إنترنت',
              onPressed: () {
                showDialog(
                  context: context,
                  useRootNavigator: true,
                  barrierColor: Colors.black.withValues(alpha: 0.65),
                  builder: (ctx) => SurahDownloadDialog(
                    surahNumber: currentAyah.surahNumber,
                    surahName: currentAyah.surahName,
                  ),
                );
              },
            ),

            const SizedBox(width: 4),

            // Minimize button (arrow down)
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down, size: 22, color: AppColors.gold),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'تصغير المشغل',
              onPressed: () {
                ref.read(mushafAudioExpandedProvider.notifier).state = false;
              },
            ),

            const SizedBox(width: 2),

            // Close button (X)
            IconButton(
              icon: Icon(Icons.close_rounded, size: 18, color: palette?.subtleText ?? (isDark ? Colors.white70 : Colors.black54)),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'إغلاق المشغل',
              onPressed: () => audioNotifier.stop(),
            ),
          ],
        ),
        if (currentAyah.numberInSurah > 1) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _scopeLabel(audioState.playbackScope),
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  color: palette?.subtleText ?? (isDark ? Colors.white60 : Colors.black54),
                ),
              ),
              const SizedBox(width: 8),
              _buildRestartSurahChip(
                audioNotifier: audioNotifier,
                isDark: isDark,
              ),
            ],
          ),
        ],
        // Error notice if audio failed (e.g. offline and not cached)
        if (audioState.errorMessage != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.wifi_off, size: 14, color: Colors.red),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    audioState.errorMessage!,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.red),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],

        // Progress indicator when duration > 0
        if (audioState.duration.inMilliseconds > 0) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: (audioState.position.inMilliseconds / audioState.duration.inMilliseconds).clamp(0.0, 1.0),
            minHeight: 3,
            backgroundColor: AppColors.gold.withValues(alpha: 0.2),
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
            borderRadius: BorderRadius.circular(2),
          ),
        ],
        const SizedBox(height: 6),

        // Controls Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // Repeat Mode Button
            _buildRepeatButton(audioState.repeatMode, audioNotifier),

            // Previous Ayah Button
            IconButton(
              icon: Icon(Icons.skip_next_rounded, size: 24, color: palette?.textColor ?? (isDark ? Colors.white : Colors.black87)),
              tooltip: 'الآية السابقة',
              onPressed: () => audioNotifier.previousAyah(),
            ),

            // Play / Pause Button with Spinner
            audioState.isLoading
                ? const SizedBox(
                    width: 44,
                    height: 44,
                    child: Padding(
                      padding: EdgeInsets.all(8.0),
                      child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.gold),
                    ),
                  )
                : IconButton(
                    iconSize: 38,
                    color: (palette?.accentColor ?? AppColors.adaptiveHeading(isDark)),
                    icon: Icon(audioState.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
                    onPressed: () => audioNotifier.togglePlayPause(),
                  ),

            // Next Ayah Button
            IconButton(
              icon: Icon(Icons.skip_previous_rounded, size: 24, color: palette?.textColor ?? (isDark ? Colors.white : Colors.black87)),
              tooltip: 'الآية التالية',
              onPressed: () => audioNotifier.nextAyah(),
            ),

            // Speed Button
            _buildSpeedButton(audioState.speed, audioNotifier),
          ],
        ),
      ],
    );
  }

  Widget _buildRepeatButton(audio.RepeatMode mode, QuranAudioNotifier notifier) {
    String label;
    audio.RepeatMode nextMode;
    switch (mode) {
      case audio.RepeatMode.once:
        label = '1x';
        nextMode = audio.RepeatMode.twice;
        break;
      case audio.RepeatMode.twice:
        label = '2x';
        nextMode = audio.RepeatMode.thrice;
        break;
      case audio.RepeatMode.thrice:
        label = '3x';
        nextMode = audio.RepeatMode.fiveTimes;
        break;
      case audio.RepeatMode.fiveTimes:
        label = '5x';
        nextMode = audio.RepeatMode.tenTimes;
        break;
      case audio.RepeatMode.tenTimes:
        label = '10x';
        nextMode = audio.RepeatMode.continuous;
        break;
      case audio.RepeatMode.continuous:
        label = '∞';
        nextMode = audio.RepeatMode.once;
        break;
    }

    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
      ),
      onPressed: () => notifier.setRepeatMode(nextMode),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.repeat, size: 16),
          const SizedBox(width: 2),
          Text(label, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildSpeedButton(double speed, QuranAudioNotifier notifier) {
    double nextSpeed;
    if (speed == 1.0) {
      nextSpeed = 1.25;
      } else if (speed == 1.25) {
      nextSpeed = 1.5;
    } else if (speed == 1.5) {
      nextSpeed = 0.75;
    } else {
      nextSpeed = 1.0;
    }

    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
      ),
      onPressed: () => notifier.setSpeed(nextSpeed),
      child: Text('${speed}x', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11)),
    );
  }

  void _showReciterSheet(BuildContext context, WidgetRef ref) {
    final quranData = ref.read(quranDataProvider);
    final audioNotifier = ref.read(quranAudioProvider.notifier);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final currentReciterId = ref.read(quranAudioProvider).reciter?.id;
    final isDark = palette?.isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final sheetBg = palette?.surfaceBg ?? (isDark ? const Color(0xFF16221C) : Colors.white);

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        String search = '';
        final sheetChild = SafeArea(
          top: false,
          child: StatefulBuilder(
            builder: (context, setModalState) {
              final list = quranData.reciters
                  .where((r) => search.isEmpty || r.name.contains(search) || r.style.contains(search))
                  .toList();
              return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              builder: (_, scrollCtrl) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            'اختر القارئ (${quranData.reciters.length} قارئاً)',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'ابحث عن قارئ (الحصري، العفاسي، المنشاوي...)',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (val) => setModalState(() => search = val.trim()),
                      ),
                    ),
                    const Divider(height: 8),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final r = list[index];
                          final isSelected = r.id == currentReciterId;
                          return ListTile(
                            leading: Icon(Icons.mic, color: isSelected ? AppColors.gold : Colors.grey),
                            title: Text(r.name, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            subtitle: Text('${r.riwayah} • ${r.style}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                            trailing: isSelected ? Icon(Icons.check, color: (palette?.accentColor ?? AppColors.adaptiveHeading(isDark))) : null,
                            onTap: () {
                              audioNotifier.setReciter(r);
                              settingsNotifier.setReciterId(r.id);
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
              );
            },
          ),
        );
        return palette != null
            ? MushafSheetThemeScope(palette: palette!, child: sheetChild)
            : sheetChild;
      },
    );
  }
}

/// Hosts a Mushaf floating audio overlay (`MushafAudioBar` or `MushafMiniFloatingPill`)
/// inside a full-screen `Stack` so the user can smoothly drag it anywhere within
/// safe screen bounds and keep its last dragged position during the reading session.
class DraggableMushafAudioOverlay extends ConsumerStatefulWidget {
  final StateProvider<Offset?> offsetProvider;
  final double bottomClearance;
  final bool alignEnd;
  final bool allowHorizontalDrag;
  final double estimatedWidth;
  final double estimatedHeight;
  final Widget child;

  const DraggableMushafAudioOverlay({
    super.key,
    required this.offsetProvider,
    required this.bottomClearance,
    this.alignEnd = false,
    this.allowHorizontalDrag = false,
    this.estimatedWidth = 340,
    this.estimatedHeight = 68,
    required this.child,
  });

  @override
  ConsumerState<DraggableMushafAudioOverlay> createState() =>
      _DraggableMushafAudioOverlayState();
}

class _DraggableMushafAudioOverlayState
    extends ConsumerState<DraggableMushafAudioOverlay> {
  final GlobalKey _childKey = GlobalKey();
  Size? _measuredSize;

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _childKey.currentContext;
      final ro = ctx?.findRenderObject();
      if (ro is RenderBox && ro.hasSize) {
        final next = ro.size;
        if (_measuredSize == null ||
            (next.width - _measuredSize!.width).abs() > 0.5 ||
            (next.height - _measuredSize!.height).abs() > 0.5) {
          setState(() => _measuredSize = next);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    final savedOffset = ref.watch(widget.offsetProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = constraints.maxWidth;
        final screenH = constraints.maxHeight;
        final viewPad = MediaQuery.viewPaddingOf(context);
        final topLimit = math.max(viewPad.top, 8.0) + 6.0;
        final bottomPad = math.max(viewPad.bottom, 8.0);
        final childW = _measuredSize?.width ??
            math.min(screenW, widget.estimatedWidth);
        final childH = _measuredSize?.height ?? widget.estimatedHeight;

        final minLeft = widget.alignEnd ? 8.0 : 0.0;
        final maxLeft = widget.alignEnd
            ? math.max(minLeft, screenW - childW - 8.0)
            : math.max(0.0, screenW - childW);
        final defaultLeft = widget.alignEnd
            ? math.max(minLeft, screenW - childW - 12.0)
            : math.max(0.0, (screenW - childW) / 2.0);

        final bottomLimit = screenH - bottomPad - widget.bottomClearance;
        final maxTop = math.max(topLimit, bottomLimit - childH);
        final defaultTop = maxTop;

        final curLeft = (savedOffset?.dx ?? defaultLeft).clamp(minLeft, maxLeft);
        final curTop = (savedOffset?.dy ?? defaultTop).clamp(topLimit, maxTop);

        void applyDelta(Offset delta) {
          final nextLeft = widget.allowHorizontalDrag
              ? (curLeft + delta.dx).clamp(minLeft, maxLeft)
              : defaultLeft;
          final nextTop = (curTop + delta.dy).clamp(topLimit, maxTop);
          ref.read(widget.offsetProvider.notifier).state =
              Offset(nextLeft, nextTop);
        }

        final dragWrapped = widget.allowHorizontalDrag
            ? GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanUpdate: (details) => applyDelta(details.delta),
                onDoubleTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(widget.offsetProvider.notifier).state = null;
                },
                child: KeyedSubtree(key: _childKey, child: widget.child),
              )
            : GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: (details) => applyDelta(details.delta),
                onDoubleTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(widget.offsetProvider.notifier).state = null;
                },
                child: KeyedSubtree(key: _childKey, child: widget.child),
              );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: curLeft,
              top: curTop,
              width: widget.alignEnd ? null : math.min(screenW, 600.0),
              child: dragWrapped,
            ),
          ],
        );
      },
    );
  }
}
