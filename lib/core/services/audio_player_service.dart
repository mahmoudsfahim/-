import 'dart:async';
import 'dart:convert';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'audio_download_service.dart';
import '../data/quran_data_provider.dart';
import '../../features/audio/domain/models/reciter.dart';
import '../../features/mushaf/data/quran_repository.dart';
import '../../features/mushaf/domain/models/ayah.dart';

enum RepeatMode { once, twice, thrice, fiveTimes, tenTimes, continuous }

enum AudioPlaybackScope {
  singleAyah,
  surahFromAyah,
  fullSurah,
  page,
}

/// Persisted last-played Surah/Ayah position so users can resume listening
/// seamlessly after closing the player or reopening the app.
class SavedListeningProgress {
  final int surahNumber;
  final String surahName;
  final int ayahInSurah;
  final int globalAyahNumber;
  final int pageNumber;
  final String? reciterId;

  const SavedListeningProgress({
    required this.surahNumber,
    required this.surahName,
    required this.ayahInSurah,
    required this.globalAyahNumber,
    required this.pageNumber,
    this.reciterId,
  });

  Map<String, dynamic> toJson() => {
        'surahNumber': surahNumber,
        'surahName': surahName,
        'ayahInSurah': ayahInSurah,
        'globalAyahNumber': globalAyahNumber,
        'pageNumber': pageNumber,
        'reciterId': reciterId,
      };

  factory SavedListeningProgress.fromJson(Map<String, dynamic> json) {
    return SavedListeningProgress(
      surahNumber: (json['surahNumber'] as num?)?.toInt() ?? 1,
      surahName: (json['surahName'] as String?) ?? '',
      ayahInSurah: (json['ayahInSurah'] as num?)?.toInt() ?? 1,
      globalAyahNumber: (json['globalAyahNumber'] as num?)?.toInt() ?? 1,
      pageNumber: (json['pageNumber'] as num?)?.toInt() ?? 1,
      reciterId: json['reciterId'] as String?,
    );
  }
}

class QuranAudioState {
  final bool isPlaying;
  final bool isLoading;
  final Ayah? currentAyah;
  final int? currentSurahNumber;
  final int? currentAyahInSurah;
  final Reciter? reciter;
  final RepeatMode repeatMode;
  final int currentRepeatCount;
  final double speed;
  final Duration position;
  final Duration duration;
  final String? errorMessage;
  final SavedListeningProgress? savedProgress;
  final AudioPlaybackScope playbackScope;
  final bool autoAdvanceSurah;

  const QuranAudioState({
    this.isPlaying = false,
    this.isLoading = false,
    this.currentAyah,
    this.currentSurahNumber,
    this.currentAyahInSurah,
    this.reciter,
    this.repeatMode = RepeatMode.once,
    this.currentRepeatCount = 1,
    this.speed = 1.0,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.errorMessage,
    this.savedProgress,
    this.playbackScope = AudioPlaybackScope.surahFromAyah,
    this.autoAdvanceSurah = true,
  });

  QuranAudioState copyWith({
    bool? isPlaying,
    bool? isLoading,
    Ayah? currentAyah,
    int? currentSurahNumber,
    int? currentAyahInSurah,
    Reciter? reciter,
    RepeatMode? repeatMode,
    int? currentRepeatCount,
    double? speed,
    Duration? position,
    Duration? duration,
    String? errorMessage,
    SavedListeningProgress? savedProgress,
    AudioPlaybackScope? playbackScope,
    bool? autoAdvanceSurah,
    bool clearError = false,
    bool clearCurrentAyah = false,
    bool clearSavedProgress = false,
  }) {
    return QuranAudioState(
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      currentAyah: clearCurrentAyah ? null : (currentAyah ?? this.currentAyah),
      currentSurahNumber: currentSurahNumber ?? this.currentSurahNumber,
      currentAyahInSurah: currentAyahInSurah ?? this.currentAyahInSurah,
      reciter: reciter ?? this.reciter,
      repeatMode: repeatMode ?? this.repeatMode,
      currentRepeatCount: currentRepeatCount ?? this.currentRepeatCount,
      speed: speed ?? this.speed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      savedProgress: clearSavedProgress ? null : (savedProgress ?? this.savedProgress),
      playbackScope: playbackScope ?? this.playbackScope,
      autoAdvanceSurah: autoAdvanceSurah ?? this.autoAdvanceSurah,
    );
  }
}

class QuranAudioNotifier extends StateNotifier<QuranAudioState> {
  final AudioPlayer _player = AudioPlayer();
  final Ref _ref;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<int?>? _currentIndexSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  List<Ayah> _currentPlaylist = [];
  int _currentPlaylistIndex = 0;

  // Transition & completion deduplication guards
  bool _isLoadingAyah = false;
  bool _isDisposed = false;
  bool _resumeAfterInterruption = false;
  int _playGeneration = 0;

  static const String _savedListeningKey = 'last_listening_progress_v1';
  static const String _autoAdvanceSurahKey = 'audio_auto_advance_surah_v1';

  QuranAudioNotifier(this._ref) : super(const QuranAudioState()) {
    _initAudioSession();
    _initPlayer();
    _loadSavedReciter();
    _loadSavedProgress();
    _loadAutoAdvanceSurah();
    _ref.listen<QuranDataState>(quranDataProvider, (prev, next) {
      if (state.reciter == null && next.reciters.isNotEmpty) {
        _loadSavedReciter();
      }
    });
  }

  Future<void> _loadSavedProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_savedListeningKey);
      if (raw == null || raw.isEmpty || _isDisposed) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final saved = SavedListeningProgress.fromJson(map);
      if (!_isDisposed && saved.surahNumber >= 1 && saved.ayahInSurah >= 1) {
        state = state.copyWith(savedProgress: saved);
      }
    } catch (e) {
      if (kDebugMode) print('Error loading saved listening progress: $e');
    }
  }

  Future<void> _saveListeningProgress(Ayah ayah) async {
    final progress = SavedListeningProgress(
      surahNumber: ayah.surahNumber,
      surahName: ayah.surahName,
      ayahInSurah: ayah.numberInSurah,
      globalAyahNumber: ayah.number,
      pageNumber: ayah.page,
      reciterId: state.reciter?.id,
    );
    if (!_isDisposed) {
      state = state.copyWith(savedProgress: progress);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedListeningKey, jsonEncode(progress.toJson()));
    } catch (e) {
      if (kDebugMode) print('Error saving listening progress: $e');
    }
  }

  Future<void> _loadAutoAdvanceSurah() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_autoAdvanceSurahKey);
      if (saved != null && !_isDisposed) {
        state = state.copyWith(autoAdvanceSurah: saved);
      }
    } catch (_) {}
  }

  Future<void> setAutoAdvanceSurah(bool enabled) async {
    if (!_isDisposed) {
      state = state.copyWith(autoAdvanceSurah: enabled);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoAdvanceSurahKey, enabled);
    } catch (_) {}
  }

  Future<void> seekTo(Duration position) async {
    if (_isDisposed) return;
    final maxMs = state.duration.inMilliseconds;
    final clampedMs = maxMs > 0 ? position.inMilliseconds.clamp(0, maxMs) : 0;
    final target = Duration(milliseconds: clampedMs);
    state = state.copyWith(position: target);
    try {
      await _player.seek(target);
    } catch (_) {}
  }

  Future<void> clearSavedListeningProgress() async {
    if (!_isDisposed) {
      state = state.copyWith(clearSavedProgress: true);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_savedListeningKey);
    } catch (_) {}
  }

  Future<void> resumeLastListening() async {
    final saved = state.savedProgress;
    if (saved == null || _isDisposed) return;
    try {
      final repo = _ref.read(quranRepositoryProvider);
      final surahAyahs = await repo.getSurahAyahs(saved.surahNumber);
      if (surahAyahs.isEmpty || _isDisposed) return;
      final target = surahAyahs
              .where((a) => a.numberInSurah == saved.ayahInSurah)
              .firstOrNull ??
          surahAyahs.first;
      await playSurah(surahAyahs, startAyah: target);
    } catch (e) {
      if (kDebugMode) print('Error resuming listening: $e');
    }
  }

  Future<void> _loadSavedReciter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId =
          prefs.getString('setting_reciter_id') ??
          prefs.getString('selected_reciter_id');
      final quranData = _ref.read(quranDataProvider);
      if (quranData.reciters.isEmpty || _isDisposed) return;

      Reciter? found;
      if (savedId != null) {
        found = quranData.reciters.where((r) => r.id == savedId).firstOrNull;
      }
      found ??= quranData.reciters.first;
      state = state.copyWith(reciter: found);
    } catch (e) {
      if (kDebugMode) print('Error loading saved reciter: $e');
    }
  }

  Future<void> _initAudioSession() async {
    try {
      await _noisySub?.cancel();
      await _interruptionSub?.cancel();
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      // Handle headphones unplugged -> pause playback immediately
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        _player.pause();
      });

      // Handle phone calls or other interruptions
      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.3);
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              _resumeAfterInterruption = _player.playing && state.currentAyah != null;
              _player.pause();
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
              break;
            case AudioInterruptionType.pause:
              if (state.currentAyah != null && _resumeAfterInterruption) {
                unawaited(_player.play());
              }
              _resumeAfterInterruption = false;
              break;
            case AudioInterruptionType.unknown:
              break;
          }
        }
      });
    } catch (e) {
      if (kDebugMode) print('AudioSession error: $e');
    }
  }

  void _initPlayer() {
    // Ensure only ONE active subscription per stream
    _playerStateSub?.cancel();
    _currentIndexSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();

    // Sync active Ayah seamlessly via ConcatenatingAudioSource currentIndexStream
    _currentIndexSub = _player.currentIndexStream.listen((idx) {
      if (_isDisposed || _isLoadingAyah || state.currentAyah == null) return;
      if (idx == null || idx < 0 || idx >= _currentPlaylist.length) return;

      _currentPlaylistIndex = idx;
      final activeAyah = _currentPlaylist[idx];
      if (state.currentAyah?.number != activeAyah.number) {
        state = state.copyWith(
          currentAyah: activeAyah,
          currentSurahNumber: activeAyah.surahNumber,
          currentAyahInSurah: activeAyah.numberInSurah,
          currentRepeatCount: 1,
          position: Duration.zero,
          clearError: true,
        );
        unawaited(_saveListeningProgress(activeAyah));
      }
      _precacheUpcomingAyahs(idx);
    });

    _playerStateSub = _player.playerStateStream.listen((playerState) {
      if (_isDisposed || state.currentAyah == null) return;
      final isPlaying = playerState.playing;
      final isBuffering =
          playerState.processingState == ProcessingState.buffering ||
          playerState.processingState == ProcessingState.loading;
      final isCompleted =
          playerState.processingState == ProcessingState.completed;
      final wasPlaying = state.isPlaying;

      state = state.copyWith(
        isPlaying: isPlaying && !isCompleted,
        isLoading: _isLoadingAyah || isBuffering,
      );

      // Persist last played (surahNumber, ayahNumber) on any pause transition
      if (wasPlaying && !isPlaying && !isCompleted && state.currentAyah != null) {
        unawaited(_saveListeningProgress(state.currentAyah!));
      }

      if (isCompleted && !_isLoadingAyah) {
        _handlePlaylistOrRepeatCompleted();
      }
    });

    _positionSub = _player.positionStream.listen((pos) {
      if (!_isDisposed && state.currentAyah != null) {
        state = state.copyWith(position: pos);
      }
    });

    _durationSub = _player.durationStream.listen((dur) {
      if (!_isDisposed && state.currentAyah != null && dur != null) {
        state = state.copyWith(duration: dur);
      }
    });
  }

  int _maxRepeatsForMode(RepeatMode mode) {
    switch (mode) {
      case RepeatMode.once:
        return 1;
      case RepeatMode.twice:
        return 2;
      case RepeatMode.thrice:
        return 3;
      case RepeatMode.fiveTimes:
        return 5;
      case RepeatMode.tenTimes:
        return 10;
      case RepeatMode.continuous:
        return 99999;
    }
  }

  Future<void> _handlePlaylistOrRepeatCompleted() async {
    if (_isLoadingAyah || _isDisposed) return;

    final maxRepeats = _maxRepeatsForMode(state.repeatMode);
    if (state.currentRepeatCount < maxRepeats && _currentPlaylist.isNotEmpty) {
      state = state.copyWith(currentRepeatCount: state.currentRepeatCount + 1);
      await _player.seek(Duration.zero, index: 0);
      await _player.play();
      return;
    }

    final lastPlayedAyah = _currentPlaylist.isNotEmpty ? _currentPlaylist.last : null;
    if (lastPlayedAyah != null && state.playbackScope != AudioPlaybackScope.singleAyah && _currentPlaylist.length > 1) {
      final surahInfo = _ref
          .read(quranDataProvider)
          .surahs
          .where((s) => s.number == lastPlayedAyah.surahNumber)
          .firstOrNull;
      if (surahInfo != null &&
          lastPlayedAyah.numberInSurah >= surahInfo.numberOfAyahs) {
        if (state.autoAdvanceSurah && lastPlayedAyah.surahNumber < 114) {
          await playFullSurah(lastPlayedAyah.surahNumber + 1);
          return;
        }
        unawaited(clearSavedListeningProgress());
      }
    }

    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      currentRepeatCount: 1,
      clearCurrentAyah: true,
    );
  }

  void _precacheUpcomingAyahs(int currentIdx) {
    final reciter = state.reciter;
    if (reciter == null || _currentPlaylist.isEmpty) return;

    final downloadService = _ref.read(audioDownloadServiceProvider);
    final end = (currentIdx + 3).clamp(0, _currentPlaylist.length - 1);
    for (int i = currentIdx + 1; i <= end; i++) {
      final upcoming = _currentPlaylist[i];
      final url = reciter.getAyahAudioUrl(
        upcoming.surahNumber,
        upcoming.numberInSurah,
      );
      unawaited(
        downloadService.cacheAyahAudioOnTheFly(
          reciter.id,
          upcoming.surahNumber,
          upcoming.numberInSurah,
          url,
        ),
      );
    }
  }

  Future<ConcatenatingAudioSource> _buildPlaylistSource(
    List<Ayah> ayahs,
    Reciter reciter, {
    int candidateOffset = 0,
  }) async {
    final downloadService = _ref.read(audioDownloadServiceProvider);
    final children = <AudioSource>[];

    for (final a in ayahs) {
      final localFile = await downloadService.getLocalAyahAudioFile(
        reciter.id,
        a.surahNumber,
        a.numberInSurah,
      );
      final mediaItem = MediaItem(
        id: '${a.surahNumber}_${a.numberInSurah}',
        album: 'المصحف المرتل',
        title: 'سورة ${a.surahName} • آية ${a.numberInSurah}',
        artist: reciter.name,
        artUri: Uri.parse(
          'https://jood-app-git-main-mahmoudsfahims-projects.vercel.app/pwa-512.png',
        ),
      );

      if (localFile != null && await localFile.exists()) {
        children.add(AudioSource.file(localFile.path, tag: mediaItem));
      } else {
        final candidates = reciter.getCandidateAudioUrls(
          a.surahNumber,
          a.numberInSurah,
          globalAyahNumber: a.number,
        );
        final urlIdx = candidateOffset.clamp(0, candidates.length - 1);
        children.add(
          AudioSource.uri(Uri.parse(candidates[urlIdx]), tag: mediaItem),
        );
      }
    }

    return ConcatenatingAudioSource(
      useLazyPreparation: true,
      children: children,
    );
  }

  /// 1. استماع لهذه الآية فقط (يتوقف بعدها مع دعم التكرار)
  Future<void> playSingleAyah(Ayah ayah) async {
    await playAyah(
      ayah,
      playlist: [ayah],
      scope: AudioPlaybackScope.singleAyah,
      singleOnly: true,
    );
  }

  /// 2. استكمال السورة من هذه الآية حتى نهايتها (مع تقليب الصفحات تلقائياً)
  Future<void> playSurahFromAyah(Ayah ayah) async {
    if (_isDisposed) return;
    try {
      final surahAyahs =
          await _ref.read(quranRepositoryProvider).getSurahAyahs(ayah.surahNumber);
      if (surahAyahs.isEmpty || _isDisposed) return;
      final target = surahAyahs
              .where((a) => a.numberInSurah == ayah.numberInSurah)
              .firstOrNull ??
          ayah;
      await playAyah(
        target,
        playlist: surahAyahs,
        scope: ayah.numberInSurah == 1
            ? AudioPlaybackScope.fullSurah
            : AudioPlaybackScope.surahFromAyah,
      );
    } catch (e) {
      if (kDebugMode) print('Error in playSurahFromAyah: $e');
    }
  }

  /// 3. تشغيل السورة كاملة من الآية رقم 1
  Future<void> playFullSurah(int surahNumber) async {
    if (_isDisposed) return;
    try {
      final surahAyahs =
          await _ref.read(quranRepositoryProvider).getSurahAyahs(surahNumber);
      if (surahAyahs.isEmpty || _isDisposed) return;
      await playAyah(
        surahAyahs.first,
        playlist: surahAyahs,
        scope: AudioPlaybackScope.fullSurah,
      );
    } catch (e) {
      if (kDebugMode) print('Error in playFullSurah: $e');
    }
  }

  /// Jump immediately back to Ayah 1 of the currently active Surah.
  Future<void> restartCurrentSurah() async {
    if (_isDisposed) return;
    final surahNum = state.currentAyah?.surahNumber ?? state.currentSurahNumber;
    if (surahNum == null) return;
    // Fast gapless seek to Ayah 1 if the full Surah is already loaded in _currentPlaylist
    if (_currentPlaylist.isNotEmpty &&
        _currentPlaylist.first.surahNumber == surahNum &&
        _currentPlaylist.first.numberInSurah == 1 &&
        _player.audioSource is ConcatenatingAudioSource &&
        !_isLoadingAyah &&
        state.errorMessage == null) {
      final firstAyah = _currentPlaylist.first;
      _currentPlaylistIndex = 0;
      state = state.copyWith(
        currentAyah: firstAyah,
        currentSurahNumber: firstAyah.surahNumber,
        currentAyahInSurah: 1,
        currentRepeatCount: 1,
        playbackScope: AudioPlaybackScope.fullSurah,
        clearError: true,
      );
      unawaited(_saveListeningProgress(firstAyah));
      await _player.seek(Duration.zero, index: 0);
      await _player.play();
      _precacheUpcomingAyahs(0);
      return;
    }
    await playFullSurah(surahNum);
  }

  /// Smart Auto-Resume Direct Play: resumes saved (surahNumber, ayahNumber)
  /// immediately if present, otherwise starts playing from [fallbackPage].
  Future<void> playOrResumeDirect({int fallbackPage = 1}) async {
    if (_isDisposed) return;
    if (state.savedProgress != null) {
      await resumeLastListening();
      return;
    }
    try {
      final pageData =
          await _ref.read(quranRepositoryProvider).getPageData(fallbackPage);
      if (pageData.ayahs.isEmpty || _isDisposed) return;
      await playSurahFromAyah(pageData.ayahs.first);
    } catch (e) {
      if (kDebugMode) print('Error in playOrResumeDirect: $e');
    }
  }

  /// تشغيل سورة كاملة أو قائمة آيات متصلة بدون فواصل (True Gapless Playback)
  Future<void> playSurah(
    List<Ayah> surahAyahs, {
    Ayah? startAyah,
    AudioPlaybackScope? scope,
  }) async {
    if (surahAyahs.isEmpty) return;
    final target = startAyah ?? surahAyahs.first;
    await playAyah(
      target,
      playlist: surahAyahs,
      scope: scope ??
          (startAyah == null || startAyah.numberInSurah == 1
              ? AudioPlaybackScope.fullSurah
              : AudioPlaybackScope.surahFromAyah),
    );
  }

  /// Play an ayah or entire playlist continuously via ConcatenatingAudioSource
  Future<void> playAyah(
    Ayah ayah, {
    List<Ayah>? playlist,
    AudioPlaybackScope? scope,
    bool singleOnly = false,
  }) async {
    if (_isDisposed) return;

    _clipOwner = null;
    final resolvedScope = scope ??
        (singleOnly
            ? AudioPlaybackScope.singleAyah
            : (playlist != null && playlist.length > 1
                ? AudioPlaybackScope.page
                : state.playbackScope));

    if (singleOnly) {
      _currentPlaylist = [ayah];
      _currentPlaylistIndex = 0;
    } else if (playlist != null && playlist.isNotEmpty) {
      _currentPlaylist = List<Ayah>.from(playlist);
      _currentPlaylistIndex =
          _currentPlaylist.indexWhere((a) => a.number == ayah.number);
      if (_currentPlaylistIndex == -1) _currentPlaylistIndex = 0;
    } else {
      final existingIdx =
          _currentPlaylist.indexWhere((a) => a.number == ayah.number);
      if (existingIdx != -1) {
        _currentPlaylistIndex = existingIdx;
        // Fast gapless seek within already-loaded playlist if source matches
        if (_player.audioSource is ConcatenatingAudioSource &&
            !_isLoadingAyah &&
            state.errorMessage == null) {
          state = state.copyWith(
            currentAyah: ayah,
            currentSurahNumber: ayah.surahNumber,
            currentAyahInSurah: ayah.numberInSurah,
            clearError: true,
          );
          unawaited(_saveListeningProgress(ayah));
          await _player.seek(Duration.zero, index: existingIdx);
          await _player.play();
          _precacheUpcomingAyahs(existingIdx);
          return;
        }
      } else {
        _currentPlaylist = [ayah];
        _currentPlaylistIndex = 0;
      }
    }

    final quranData = _ref.read(quranDataProvider);
    final reciter = state.reciter ??
        (quranData.reciters.isNotEmpty ? quranData.reciters.first : null);
    if (reciter == null) return;

    final int generation = ++_playGeneration;
    _isLoadingAyah = true;

    state = state.copyWith(
      isLoading: true,
      isPlaying: false,
      currentAyah: ayah,
      currentSurahNumber: ayah.surahNumber,
      currentAyahInSurah: ayah.numberInSurah,
      reciter: reciter,
      currentRepeatCount: 1,
      playbackScope: resolvedScope,
      clearError: true,
    );
    unawaited(_saveListeningProgress(ayah));

    try {
      await _player.stop();
      await _player.setLoopMode(
        state.repeatMode == RepeatMode.continuous ? LoopMode.all : LoopMode.off,
      );

      // Attempt primary -> single retry -> mirror fallback CDN without skipping ayahs
      Object? lastError;
      for (final offset in const [0, 0, 1, 2]) {
        if (_isDisposed || generation != _playGeneration) return;
        try {
          final concatSource = await _buildPlaylistSource(
            _currentPlaylist,
            reciter,
            candidateOffset: offset,
          );
          if (_isDisposed || generation != _playGeneration) return;

          await _player.setAudioSource(
            concatSource,
            initialIndex: _currentPlaylistIndex,
            initialPosition: Duration.zero,
          );
          if (_isDisposed || generation != _playGeneration) return;
          await _player.setSpeed(state.speed);
          if (_isDisposed || generation != _playGeneration) return;

          _isLoadingAyah = false;
          unawaited(_player.play());
          _precacheUpcomingAyahs(_currentPlaylistIndex);
          return;
        } catch (err) {
          lastError = err;
          if (kDebugMode) {
            print(
              'Gapless playlist load failed (offset=$offset) for ${ayah.surahNumber}:${ayah.numberInSurah}: $err',
            );
          }
        }
      }

      throw lastError ?? Exception('تعذر تحميل التلاوة الصوتية');
    } catch (e) {
      if (kDebugMode) print('Error playing audio (staying on current ayah): $e');
      if (generation == _playGeneration) {
        _isLoadingAyah = false;
      }
      if (!_isDisposed && generation == _playGeneration) {
        state = state.copyWith(
          isLoading: false,
          isPlaying: false,
          errorMessage:
              'تعذر تشغيل الصوت للقارئ المحدد. يرجى التحقق من الاتصال بالإنترنت ثم إعادة المحاولة.',
        );
      }
    }
  }

  // just_audio_background supports a single active platform player.
  // Practice and lesson clips share that player without updating Quran progress.
  Object? _clipOwner;

  Future<void> stopClip(Object owner) async {
    if (!_isDisposed && identical(_clipOwner, owner)) await stop();
  }

  Future<void> playClip(Object owner, AudioSource source, {VoidCallback? onReady}) async {
    if (_isDisposed) return;
    final stopped = stop();
    final generation = _playGeneration;
    _clipOwner = owner;
    _currentPlaylist = [];
    _currentPlaylistIndex = 0;
    bool current() => !_isDisposed && generation == _playGeneration;
    try {
      await stopped;
      if (!current()) return;
      final session = await AudioSession.instance;
      if (!current()) return;
      await session.configure(const AudioSessionConfiguration.music());
      if (!current()) return;
      await _player.setLoopMode(LoopMode.off);
      if (!current()) return;
      await _player.setSpeed(1.0);
      if (!current()) return;
      await _player.setAudioSource(source);
      if (!current()) return;
      onReady?.call();
      await _player.play();
    } catch (_) {
      if (current()) rethrow;
    } finally {
      if (current()) await stopClip(owner);
    }
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      if (state.currentAyah != null) {
        unawaited(_saveListeningProgress(state.currentAyah!));
      }
      await _player.pause();
    } else if (state.errorMessage != null && state.currentAyah != null) {
      await playAyah(state.currentAyah!);
    } else {
      await _player.play();
    }
  }

  Future<void> stop() async {
    _clipOwner = null;
    _resumeAfterInterruption = false;
    final ayahToSave = state.currentAyah;
    _playGeneration++;
    _isLoadingAyah = false;
    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      clearCurrentAyah: true,
      clearError: true,
    );
    if (ayahToSave != null) {
      unawaited(_saveListeningProgress(ayahToSave));
    }
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> nextAyah() async {
    if (_isLoadingAyah) return;
    if (_player.hasNext) {
      await _player.seekToNext();
      await _player.play();
      return;
    }
    if (_currentPlaylistIndex + 1 < _currentPlaylist.length) {
      _currentPlaylistIndex++;
      await playAyah(_currentPlaylist[_currentPlaylistIndex]);
    }
  }

  Future<void> previousAyah() async {
    if (_isLoadingAyah) return;
    if (_player.hasPrevious) {
      await _player.seekToPrevious();
      await _player.play();
      return;
    }
    if (_currentPlaylistIndex > 0) {
      _currentPlaylistIndex--;
      await playAyah(_currentPlaylist[_currentPlaylistIndex]);
    }
  }

  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    state = state.copyWith(speed: clamped);
    await _player.setSpeed(clamped);
  }

  void setRepeatMode(RepeatMode mode) {
    state = state.copyWith(repeatMode: mode, currentRepeatCount: 1);
    _player.setLoopMode(
      mode == RepeatMode.continuous ? LoopMode.all : LoopMode.off,
    );
  }

  Future<void> setReciter(Reciter reciter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_reciter_id', reciter.id);
      await prefs.setString('setting_reciter_id', reciter.id);
    } catch (e) {
      if (kDebugMode) print('Error saving reciter: $e');
    }

    final wasPlaying = state.isPlaying;
    final currentAyah = state.currentAyah;

    _playGeneration++;
    _isLoadingAyah = false;
    await _player.stop();
    state = state.copyWith(
      reciter: reciter,
      isLoading: wasPlaying,
      isPlaying: false,
      clearError: true,
    );

    if (currentAyah != null && wasPlaying) {
      await playAyah(currentAyah, playlist: _currentPlaylist);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _noisySub?.cancel();
    _interruptionSub?.cancel();
    _playerStateSub?.cancel();
    _currentIndexSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _player.dispose();
    super.dispose();
  }
}

final quranAudioProvider =
    StateNotifierProvider<QuranAudioNotifier, QuranAudioState>((ref) {
  return QuranAudioNotifier(ref);
});
