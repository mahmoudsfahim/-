import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'audio_download_service.dart';
import '../data/quran_data_provider.dart';
import '../../features/audio/domain/models/reciter.dart';
import '../../features/mushaf/domain/models/ayah.dart';

enum RepeatMode { once, twice, thrice, fiveTimes, tenTimes, continuous }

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
    bool clearError = false,
    bool clearCurrentAyah = false,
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
  int _playGeneration = 0;

  QuranAudioNotifier(this._ref) : super(const QuranAudioState()) {
    _initAudioSession();
    _initPlayer();
    _loadSavedReciter();
    _ref.listen<QuranDataState>(quranDataProvider, (prev, next) {
      if (state.reciter == null && next.reciters.isNotEmpty) {
        _loadSavedReciter();
      }
    });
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
              _player.pause();
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
              break;
            case AudioInterruptionType.pause:
              _player.play();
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
      if (_isDisposed || _isLoadingAyah) return;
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
      }
      _precacheUpcomingAyahs(idx);
    });

    _playerStateSub = _player.playerStateStream.listen((playerState) {
      if (_isDisposed) return;
      final isPlaying = playerState.playing;
      final isBuffering =
          playerState.processingState == ProcessingState.buffering ||
          playerState.processingState == ProcessingState.loading;
      final isCompleted =
          playerState.processingState == ProcessingState.completed;

      state = state.copyWith(
        isPlaying: isPlaying && !isCompleted,
        isLoading: _isLoadingAyah || isBuffering,
      );

      if (isCompleted && !_isLoadingAyah) {
        _handlePlaylistOrRepeatCompleted();
      }
    });

    _positionSub = _player.positionStream.listen((pos) {
      if (!_isDisposed) {
        state = state.copyWith(position: pos);
      }
    });

    _durationSub = _player.durationStream.listen((dur) {
      if (!_isDisposed && dur != null) {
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

  /// تشغيل سورة كاملة أو قائمة آيات متصلة بدون فواصل (True Gapless Playback)
  Future<void> playSurah(List<Ayah> surahAyahs, {Ayah? startAyah}) async {
    if (surahAyahs.isEmpty) return;
    final target = startAyah ?? surahAyahs.first;
    await playAyah(target, playlist: surahAyahs);
  }

  /// Play an ayah or entire playlist continuously via ConcatenatingAudioSource
  Future<void> playAyah(Ayah ayah, {List<Ayah>? playlist}) async {
    if (_isDisposed) return;

    if (playlist != null && playlist.isNotEmpty) {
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
      clearError: true,
    );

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
          await _player.setSpeed(state.speed);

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

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else if (state.errorMessage != null && state.currentAyah != null) {
      await playAyah(state.currentAyah!);
    } else {
      await _player.play();
    }
  }

  Future<void> stop() async {
    _playGeneration++;
    _isLoadingAyah = false;
    await _player.stop();
    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      clearCurrentAyah: true,
      clearError: true,
    );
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
