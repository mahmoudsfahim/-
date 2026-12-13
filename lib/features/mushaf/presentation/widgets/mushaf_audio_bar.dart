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

/// State provider for controlling whether the Mushaf Audio Bar is expanded or compact.
final mushafAudioExpandedProvider = StateProvider<bool>((ref) => true);

/// Session-persisted drag positions (null = default docked position) so the user
/// can freely drag the audio player anywhere without covering ayahs.
final mushafAudioOffsetProvider = StateProvider<Offset?>((ref) => null);
final mushafMiniPillOffsetProvider = StateProvider<Offset?>((ref) => null);

class MushafAudioBar extends ConsumerWidget {
  final MushafPaperPalette? palette;
  final EdgeInsetsGeometry margin;
  final bool showDragHandle;
  final bool compactOnly;

  const MushafAudioBar({
    super.key,
    this.palette,
    this.margin = const EdgeInsets.symmetric(horizontal: 12),
    this.showDragHandle = false,
    this.compactOnly = false,
  });

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 359999);
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _nextSurahLabel(QuranDataState quranData, int currentSurahNumber) {
    if (currentSurahNumber >= 114) {
      return '(ختام المصحف الشريف)';
    }
    final nextSurah = quranData.surahs
        .where((s) => s.number == currentSurahNumber + 1)
        .firstOrNull;
    if (nextSurah != null && nextSurah.name.isNotEmpty) {
      return '(التالي: سورة ${nextSurah.name})';
    }
    return '(التالي: سورة ${currentSurahNumber + 1})';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioState = ref.watch(quranAudioProvider);
    final quranData = ref.watch(quranDataProvider);
    final audioNotifier = ref.read(quranAudioProvider.notifier);
    final isDark = palette?.isDark ?? (Theme.of(context).brightness == Brightness.dark);

    if (audioState.currentAyah == null) {
      return const SizedBox.shrink();
    }

    final currentAyah = audioState.currentAyah!;
    final reciterName = audioState.reciter?.name ?? 'القارئ المعتمد';
    final cardBg = palette?.surfaceBg ?? (isDark ? const Color(0xFF1B2723) : const Color(0xFFFAF9F5));
    final cardBorder = palette?.surfaceBorder ?? AppColors.gold.withValues(alpha: 0.42);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            margin: margin,
            padding: compactOnly
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7)
                : const EdgeInsets.fromLTRB(14, 8, 14, 10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(compactOnly ? 18 : 22),
              border: Border.all(color: cardBorder, width: 1.1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.14),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: compactOnly
                ? _buildCompactBar(
                    context: context,
                    ref: ref,
                    audioState: audioState,
                    audioNotifier: audioNotifier,
                    currentAyah: currentAyah,
                    reciterName: reciterName,
                    isDark: isDark,
                  )
                : _buildFullMockupCard(
                    context: context,
                    ref: ref,
                    quranData: quranData,
                    audioState: audioState,
                    audioNotifier: audioNotifier,
                    currentAyah: currentAyah,
                    reciterName: reciterName,
                    isDark: isDark,
                  ),
          ),
        ),
      ),
    );
  }

  /// Pixel-accurate modern floating audio card matching the reference mockup:
  /// - Centered gold drag handle
  /// - Header: Reciter pill + Surah/Ayah & Next Surah + Auto-Advance toggle + Close (×)
  /// - Action chips: "استكمال من آخر توقف (آية X)" + "من البداية" (when past Ayah 1)
  /// - Interactive gold progress slider with elapsed (left) & remaining (right) times
  /// - Main controls: Repeat (1x) • Prev • Emerald Circle Play/Pause • Next • Speed (1.0x)
  Widget _buildFullMockupCard({
    required BuildContext context,
    required WidgetRef ref,
    required QuranDataState quranData,
    required QuranAudioState audioState,
    required QuranAudioNotifier audioNotifier,
    required dynamic currentAyah,
    required String reciterName,
    required bool isDark,
  }) {
    final textColor = palette?.textColor ?? (isDark ? Colors.white : const Color(0xFF1A1F1C));
    final subtleColor = palette?.subtleText ?? (isDark ? Colors.white60 : const Color(0xFF777E79));
    final goldColor = const Color(0xFFD4AF37);
    final goldPillBg = isDark ? const Color(0xFF2C281C) : const Color(0xFFF3EBD6);
    final outlineBg = isDark ? const Color(0xFF1F2B26) : Colors.white;
    final outlineBorder = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : const Color(0xFFD9DDD9);
    final emeraldBtnBg = isDark ? const Color(0xFF145A43) : const Color(0xFF0E3D2E);

    final saved = audioState.savedProgress;
    final showRestartChip = currentAyah.numberInSurah > 1;
    final nextSurahText = _nextSurahLabel(quranData, currentAyah.surahNumber as int);

    final durationMs = audioState.duration.inMilliseconds;
    final posMs = audioState.position.inMilliseconds.clamp(0, durationMs > 0 ? durationMs : 0);
    final remaining = Duration(milliseconds: math.max(0, durationMs - posMs));
    final sliderMax = durationMs > 0 ? durationMs.toDouble() : 1.0;
    final sliderVal = durationMs > 0 ? posMs.toDouble().clamp(0.0, sliderMax) : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top centered gold drag handle pill
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: goldColor.withValues(alpha: isDark ? 0.65 : 0.55),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),

        // Row 1: Reciter Pill | Surah & Next Surah | Auto-Advance Switch | Close (×)
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Reciter selector compact gold pill (👤 ▾)
            Tooltip(
              message: reciterName,
              child: Material(
                color: goldPillBg,
                borderRadius: BorderRadius.circular(11),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => _showReciterSheet(context, ref),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person, size: 16, color: goldColor),
                        Icon(Icons.arrow_drop_down, size: 16, color: goldColor),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),

            // Surah • Ayah + (التالي: سورة ...)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showReciterSheet(context, ref),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'سورة ${currentAyah.surahName} • آية ${currentAyah.numberInSurah}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      nextSurahText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: subtleColor,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Auto-advance Surah toggle (تتابع تلقائي / السورة التالية)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticFeedback.selectionClick();
                audioNotifier.setAutoAdvanceSurah(!audioState.autoAdvanceSurah);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GoldTogglePill(
                    value: audioState.autoAdvanceSurah,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'تتابع تلقائي',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                          height: 1.15,
                        ),
                      ),
                      Text(
                        '(السورة التالية)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 9.2,
                          color: subtleColor,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),

            // Close (×) button
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => audioNotifier.stop(),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 20, color: subtleColor),
              ),
            ),
          ],
        ),

        // Row 2: Quick Chips ("استكمال من آخر توقف (آية X)" + "من البداية")
        if (saved != null || showRestartChip) ...[
          const SizedBox(height: 9),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (saved != null)
                Material(
                  color: goldPillBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      audioNotifier.resumeLastListening();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: goldColor.withValues(alpha: isDark ? 0.45 : 0.35),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 14,
                            color: isDark ? AppColors.goldLight : const Color(0xFF9C7622),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'استكمال من آخر توقف (آية ${saved.ayahInSurah})',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppColors.goldLight : const Color(0xFF3A311F),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (showRestartChip)
                Material(
                  color: outlineBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      audioNotifier.restartCurrentSurah();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: outlineBorder, width: 1.0),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.replay_rounded, size: 14, color: subtleColor),
                          const SizedBox(width: 5),
                          Text(
                            'من البداية',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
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
              borderRadius: BorderRadius.circular(10),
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

        // Row 3: Interactive Gold Progress Slider (Elapsed on Left, Remaining on Right)
        const SizedBox(height: 4),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              SizedBox(
                width: 38,
                child: Text(
                  _formatDuration(Duration(milliseconds: posMs)),
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: subtleColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.2,
                    activeTrackColor: goldColor,
                    inactiveTrackColor: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : const Color(0xFFDCDFD9),
                    thumbColor: goldColor,
                    overlayColor: goldColor.withValues(alpha: 0.22),
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.0),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
                  ),
                  child: Slider(
                    value: sliderVal,
                    min: 0.0,
                    max: sliderMax,
                    onChanged: durationMs > 0
                        ? (val) => audioNotifier.seekTo(Duration(milliseconds: val.round()))
                        : null,
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '-${_formatDuration(remaining)}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: subtleColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Row 4: Main Playback Controls (Repeat • Prev • Emerald Circle Play/Pause • Next • Speed)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Far Right (RTL start): Repeat (1x 🔁)
            _buildRepeatButton(audioState.repeatMode, audioNotifier, textColor),

            // Previous Ayah
            IconButton(
              icon: Icon(Icons.skip_next_rounded, size: 26, color: textColor),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
              tooltip: 'الآية السابقة',
              onPressed: () => audioNotifier.previousAyah(),
            ),

            // Center: Prominent Dark Emerald Circle Play/Pause Button
            Material(
              color: audioState.errorMessage != null ? AppColors.errorRed : emeraldBtnBg,
              shape: const CircleBorder(),
              elevation: 4,
              shadowColor: emeraldBtnBg.withValues(alpha: 0.4),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: audioState.isLoading
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        if (audioState.errorMessage != null) {
                          audioNotifier.playAyah(currentAyah);
                        } else {
                          audioNotifier.togglePlayPause();
                        }
                      },
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Center(
                    child: audioState.isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.goldLight,
                            ),
                          )
                        : Icon(
                            audioState.errorMessage != null
                                ? Icons.refresh_rounded
                                : (audioState.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded),
                            size: 27,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
            ),

            // Next Ayah
            IconButton(
              icon: Icon(Icons.skip_previous_rounded, size: 26, color: textColor),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
              tooltip: 'الآية التالية',
              onPressed: () => audioNotifier.nextAyah(),
            ),

            // Far Left (RTL end): Speed (1.0x)
            _buildSpeedButton(audioState.speed, audioNotifier, textColor),
          ],
        ),
      ],
    );
  }

  /// Slim 1-row bar used on non-Mushaf tabs (Practice / Tajweed / Progress)
  Widget _buildCompactBar({
    required BuildContext context,
    required WidgetRef ref,
    required QuranAudioState audioState,
    required QuranAudioNotifier audioNotifier,
    required dynamic currentAyah,
    required String reciterName,
    required bool isDark,
  }) {
    final textColor = palette?.textColor ?? (isDark ? Colors.white : const Color(0xFF1A1F1C));
    final subtleColor = palette?.subtleText ?? (isDark ? Colors.white60 : const Color(0xFF777E79));
    final emeraldBtnBg = isDark ? const Color(0xFF145A43) : const Color(0xFF0E3D2E);

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => _showReciterSheet(context, ref),
            borderRadius: BorderRadius.circular(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  reciterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.gold,
                  ),
                ),
                Text(
                  'سورة ${currentAyah.surahName} • آية ${currentAyah.numberInSurah}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: emeraldBtnBg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => audioNotifier.togglePlayPause(),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                audioState.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          icon: Icon(Icons.close_rounded, size: 19, color: subtleColor),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          onPressed: () => audioNotifier.stop(),
        ),
      ],
    );
  }

  Widget _buildRepeatButton(
    audio.RepeatMode mode,
    QuranAudioNotifier notifier,
    Color textColor,
  ) {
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        minimumSize: const Size(44, 34),
        foregroundColor: textColor,
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        notifier.setRepeatMode(nextMode);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.repeat_rounded, size: 17, color: textColor),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedButton(
    double speed,
    QuranAudioNotifier notifier,
    Color textColor,
  ) {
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        minimumSize: const Size(44, 34),
        foregroundColor: textColor,
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        notifier.setSpeed(nextSpeed);
      },
      child: Text(
        '${speed}x',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.bold,
          fontSize: 12,
          color: textColor,
        ),
      ),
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
        final leftSafe = math.max(viewPad.left, 8.0);
        final rightSafe = math.max(viewPad.right, 8.0);
        final childW = _measuredSize?.width ??
            math.min(screenW - leftSafe - rightSafe, widget.estimatedWidth);
        final childH = _measuredSize?.height ?? widget.estimatedHeight;

        final minLeft = widget.alignEnd ? leftSafe : viewPad.left;
        final maxLeft = widget.alignEnd
            ? math.max(minLeft, screenW - childW - rightSafe)
            : math.max(minLeft, screenW - childW - viewPad.right);
        final defaultLeft = widget.alignEnd
            ? math.max(minLeft, screenW - childW - math.max(rightSafe, 12.0))
            : math.max(minLeft, (screenW - childW) / 2.0);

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


class _GoldTogglePill extends StatelessWidget {
  final bool value;
  final bool isDark;

  const _GoldTogglePill({
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final activeTrack = const Color(0xFFD4AF37);
    final inactiveTrack =
        isDark ? Colors.white.withValues(alpha: 0.22) : const Color(0xFFD3D7D3);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: 38,
      height: 22,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: value ? activeTrack : inactiveTrack,
        borderRadius: BorderRadius.circular(14),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: value ? Alignment.centerLeft : Alignment.centerRight,
        child: Container(
          width: 17,
          height: 17,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1)),
            ],
          ),
        ),
      ),
    );
  }
}
