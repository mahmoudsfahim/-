import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_download_service.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/vibrant_buttons.dart';
import '../../mushaf/data/quran_repository.dart';
import '../../mushaf/domain/models/ayah.dart';
import '../../quran/domain/models/surah.dart';
import '../../settings/presentation/settings_screen.dart';
import '../domain/models/evaluation_models.dart';
import '../services/audio_recording_service.dart';
import '../services/gemini_recitation_service.dart';
import '../services/quran_whisper_service.dart';
import '../services/recitation_evaluator.dart';
import '../services/speech_recognition_service.dart';
import 'widgets/recitation_level_selector.dart';
import 'widgets/recitation_breakdown.dart';

class PracticeStudioScreen extends ConsumerStatefulWidget {
  final int? initialSurah;
  final int? initialAyah;
  final String? routeKey;

  const PracticeStudioScreen({
    super.key,
    this.initialSurah,
    this.initialAyah,
    this.routeKey,
  });

  @override
  ConsumerState<PracticeStudioScreen> createState() => _PracticeStudioScreenState();
}

class _PracticeStudioScreenState extends ConsumerState<PracticeStudioScreen>
    with SingleTickerProviderStateMixin {
  late int _selectedSurah;
  late int _selectedAyah;
  final AudioRecordingService _recordingService = AudioRecordingService();
  final SpeechRecognitionService _speechService = SpeechRecognitionService();
  final QuranWhisperService _whisperService = QuranWhisperService();
  QuranAudioNotifier? _audio;
  int _session = 0;
  int _clip = 0;
  bool _transitioning = false;

  bool _active(int session) => mounted && session == _session;
  bool get _busy => _isRecording || _transitioning || _isEvaluatingWithAi;

  bool _isRecording = false;
  bool _isUsingSpeechMode = false;
  bool _isWhisperReady = false;
  int _recordSeconds = 0;
  int _recordDurationMs = 0;
  String? _recordedFilePath;
  String _liveTranscript = '';
  bool _hasCompletedSession = false;

  bool _isPlayingReference = false;
  bool _isPlayingUserAudio = false;

  bool _isEvaluatingWithAi = false;
  String _evaluatingLabel = 'جاري تحليل التلاوة...';
  String? _aiEvaluationError;
  RecitationEvaluationResult? _evaluationResult;

  late AnimationController _pulseController;
  bool _isTextMasked = false;

  Ayah? _currentAyahData;
  bool _isLoadingAyah = false;

  @override
  void initState() {
    super.initState();
    _selectedSurah = widget.initialSurah ?? 1;
    _selectedAyah = widget.initialAyah ?? 1;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _loadCurrentAyah();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkMicrophonePermission();
      }
    });
  }

  @override
  void didUpdateWidget(covariant PracticeStudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final hasTargetParam = widget.initialSurah != null || widget.initialAyah != null;
    final targetChanged =
        widget.initialSurah != oldWidget.initialSurah ||
        widget.initialAyah != oldWidget.initialAyah ||
        (hasTargetParam && widget.routeKey != oldWidget.routeKey);

    if (targetChanged && hasTargetParam) {
      final nextSurah = widget.initialSurah ?? _selectedSurah;
      final nextAyah = widget.initialAyah ?? 1;
      if (_isRecording) {
        _pulseController.stop();
        _pulseController.reset();
        if (_isUsingSpeechMode) {
          _speechService.stopListening();
        } else {
          _recordingService.stopAndRelease();
        }
      }
      setState(() {
        _isRecording = false;
        _selectedSurah = nextSurah;
        _selectedAyah = nextAyah;
      });
      _loadCurrentAyah();
    }
  }

  Future<void> _checkMicrophonePermission() async {
    final status = await _recordingService.getPermissionStatus();
    if (status.isDenied) {
      if (!mounted) return;
      _showPermissionRationaleDialog();
    }
  }

  void _showPermissionRationaleDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.mic, color: AppColors.gold, size: 28),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'إذن الميكروفون للتسميع',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: const Text(
          'يحتاج استوديو التسميع في تطبيق «جَوِّدْ» إلى استخدام الميكروفون لتسجيل تلاوتك القرآنية ومقارنة الكلمات بالآية.\n\nيعمل Whisper محلياً. عند تفعيل Gemini يُرسل التسجيل إلى Google للتحليل بعد إيقاف التسجيل.',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('لاحقاً', style: TextStyle(fontFamily: 'Cairo')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.deepEmerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _recordingService.requestPermission();
            },
            child: const Text('متابعة ومنح الإذن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _loadCurrentAyah() async {
    final session = ++_session;
    ++_clip;
    _audio?.stopClip(this);
    setState(() {
      _transitioning = false;
      _isEvaluatingWithAi = false;
      _currentAyahData = null;
      _isLoadingAyah = true;
      _recordedFilePath = null;
      _liveTranscript = '';
      _hasCompletedSession = false;
      _recordSeconds = 0;
      _recordDurationMs = 0;
      _evaluationResult = null;
      _aiEvaluationError = null;
      _isPlayingReference = false;
      _isPlayingUserAudio = false;
    });

    final repo = ref.read(quranRepositoryProvider);
    try {
      final match = await repo.getAyah(_selectedSurah, _selectedAyah);
      if (!mounted || session != _session) return;
      if (match?.surahNumber == _selectedSurah && match?.numberInSurah == _selectedAyah) {
        _currentAyahData = match;
      }
    } catch (error) {
      debugPrint('Failed to load practice verse: $error');
    } finally {
      if (_active(session)) setState(() => _isLoadingAyah = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_transitioning || _isEvaluatingWithAi || _currentAyahData == null) return;
    if (!_isRecording) ++_session;
    final session = _session;
    setState(() => _transitioning = true);
    try {
      await _changeRecording(session);
    } finally {
      if (_active(session)) setState(() => _transitioning = false);
    }
  }

  Future<void> _changeRecording(int session) async {
    final status = await _recordingService.getPermissionStatus();
    if (!mounted || session != _session) return;
    if (status.isPermanentlyDenied) {
      if (mounted && session == _session) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('إذن الميكروفون مطلوب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            content: const Text(
              'تم رفض إذن الميكروفون سابقاً. يرجى فتح إعدادات التطبيق وتفعيل الميكروفون لتتمكن من التسميع الصوتي.',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.deepEmerald, foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  openAppSettings();
                },
                child: const Text('فتح الإعدادات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      }
      return;
    }

    if (_isRecording) {
      _pulseController.stop();
      _pulseController.reset();

      if (_isUsingSpeechMode) {
        try {
          final transcript = await _speechService.stopListening();
          if (!mounted || session != _session) return;
          setState(() {
            _isRecording = false;
            _liveTranscript = transcript;
            _hasCompletedSession = true;
          });
          await _evaluateBuiltInSpeech(transcript);
        } catch (e, st) {
          debugPrint('Speech stop/evaluation error: $e\n$st');
          if (!mounted || session != _session) return;
          setState(() {
            _isRecording = false;
            _isEvaluatingWithAi = false;
            _hasCompletedSession = true;
            _aiEvaluationError = 'حدث خطأ أثناء إيقاف الاستماع وتحليل التلاوة. يرجى المحاولة مجدداً.';
          });
        }
        return;
      }

      try {
        final path = await _recordingService.stopRecording();
        final durationMs = _recordingService.lastDurationMs;
        final durationSec = _recordingService.secondsRecorded;

        if (!mounted || session != _session) return;
        setState(() {
          _isRecording = false;
          _recordedFilePath = path;
          _recordDurationMs = durationMs;
          _recordSeconds = durationSec;
          _hasCompletedSession = path != null && (durationMs >= 600 || durationSec >= 1);
        });

        if (path == null || (durationMs < 600 && durationSec < 1)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('التسجيل قصير جداً (أقل من ثانية). يرجى التلاوة بوضوح وإعادة التسجيل.')),
          );
        } else {
          final hasGeminiKey = await GeminiRecitationService.isKeyAvailable();
          if (!mounted || session != _session) return;
          if (hasGeminiKey) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تسجيل تلاوتك بنجاح. جاري فحص التشكيل وأحكام التجويد...')),
            );
            await _evaluateWithGemini();
          } else {
            await _evaluateWithWhisper(path);
          }
        }
      } catch (e, st) {
        debugPrint('WAV stop/evaluation error: $e\n$st');
        if (!mounted || session != _session) return;
        setState(() {
          _isRecording = false;
          _isEvaluatingWithAi = false;
          _hasCompletedSession = true;
          _aiEvaluationError = 'تعذر إتمام معالجة التسجيل الصوتي بأمان. يرجى المحاولة مرة أخرى.';
        });
      }
    } else {
      ++_clip;
      await ref.read(quranAudioProvider.notifier).stop();
      if (!mounted || session != _session) return;

      final hasGeminiKey = await GeminiRecitationService.isKeyAvailable();
      if (!mounted || session != _session) return;
      var whisperReady = await _whisperService.isModelReady();
      if (!hasGeminiKey && !whisperReady) {
        whisperReady = await _whisperService.ensureBundledModelReady();
      }
      if (!mounted || session != _session) return;

      final useWavMode = hasGeminiKey || whisperReady;

      setState(() {
        _isWhisperReady = whisperReady;
        _isPlayingReference = false;
        _isPlayingUserAudio = false;
        _evaluationResult = null;
        _aiEvaluationError = null;
        _hasCompletedSession = false;
        _liveTranscript = '';
        _recordedFilePath = null;
        _isUsingSpeechMode = !useWavMode;
      });

      if (useWavMode) {
        // Primary Offline Tarteel Quran Mode (or Gemini Pro Mode if configured):
        // Records crystal-clear WAV directly on any Android device without OS voice packs.
        final started = await _recordingService.startRecording(
          onTick: (sec) {
            if (_active(session)) setState(() => _recordSeconds = sec);
          },
        );
        if (started && !_active(session)) {
          await _recordingService.stopAndRelease();
          return;
        }
        if (started && _active(session)) {
          _pulseController.repeat(reverse: true);
          setState(() {
            _isRecording = true;
            _recordSeconds = 0;
            _recordDurationMs = 0;
          });
        } else if (!started && mounted && session == _session) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر بدء التسجيل. يرجى التأكد من منح إذن الميكروفون.')),
          );
        }
      } else {
        // Emergency fallback to Android SpeechRecognizer only if bundled asset copy failed
        final micOk = status.isGranted || await _recordingService.requestPermission();
        if (!mounted || session != _session) return;
        if (!micOk) {
          if (mounted && session == _session) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('يرجى منح إذن الميكروفون لبدء التسميع.')),
            );
          }
          return;
        }

        final started = await _speechService.startListening(
          onResult: (transcript, isFinal) {
            if (!mounted || session != _session) return;
            setState(() {
              _liveTranscript = transcript;
            });
          },
          onTick: (sec) {
            if (_active(session)) setState(() => _recordSeconds = sec);
          },
          onListeningChanged: (listening) {
            if (!mounted || session != _session) return;
            if (!listening && !_transitioning && _isRecording && _isUsingSpeechMode) {
              _pulseController.stop();
              _pulseController.reset();
              final finalTranscript = _speechService.latestTranscript.isNotEmpty
                  ? _speechService.latestTranscript
                  : _liveTranscript;
              setState(() {
                _isRecording = false;
                _liveTranscript = finalTranscript;
                _hasCompletedSession = true;
              });
              _evaluateBuiltInSpeech(finalTranscript);
            }
          },
          onError: (err) {
            if (!mounted || session != _session) return;
            if (_liveTranscript.trim().isEmpty && _speechService.latestTranscript.trim().isEmpty) {
              setState(() {
                _isRecording = false;
                _hasCompletedSession = true;
                _aiEvaluationError = err;
              });
            }
          },
        );

        if (started && !_active(session)) {
          await _speechService.stopListening();
          return;
        }
        if (started && _active(session)) {
          _pulseController.repeat(reverse: true);
          setState(() {
            _isRecording = true;
            _recordSeconds = 0;
            _recordDurationMs = 0;
          });
        } else if (!started && mounted && session == _session) {
          setState(() {
            _hasCompletedSession = true;
            _aiEvaluationError = _speechService.lastError ??
                'تعذر بدء التسميع الصوتي على هذا الجهاز.';
          });
        }
      }
    }
  }

  Future<void> _reEvaluateCurrentRecording() async {
    final session = _session;
    if (_busy || _recordedFilePath == null) return;
    final hasGeminiKey = await GeminiRecitationService.isKeyAvailable();
    if (!mounted || session != _session) return;
    if (hasGeminiKey) {
      await _evaluateWithGemini();
    } else {
      await _evaluateWithWhisper(_recordedFilePath!);
    }
  }

  Future<void> _evaluateWithWhisper(String wavPath) async {
    final session = _session;
    final ayahData = _currentAyahData;
    if (ayahData == null) return;

    setState(() {
      _isEvaluatingWithAi = true;
      _evaluatingLabel = 'جاري تفريغ وتحليل التلاوة بالمصحح القرآني المدمج...';
      _aiEvaluationError = null;
    });

    try {
      final transcript = await _whisperService.transcribeAudio(wavPath);
      if (!mounted || session != _session) return;

      if (transcript == null) {
        setState(() {
          _isEvaluatingWithAi = false;
          _aiEvaluationError = _whisperService.lastError ?? 'تعذر تحليل التلاوة محلياً.';
        });
        return;
      }

      setState(() => _liveTranscript = transcript);
      await _evaluateBuiltInSpeech(transcript);
    } catch (e, st) {
      debugPrint('_evaluateWithWhisper unhandled error: $e\n$st');
      if (!mounted || session != _session) return;
      setState(() {
        _isEvaluatingWithAi = false;
        _aiEvaluationError = 'حدث خطأ غير متوقع أثناء فحص التلاوة. يرجى إعادة التسجيل.';
      });
    }
  }

  Future<void> _evaluateBuiltInSpeech(String transcript) async {
    final session = _session;
    final ayahData = _currentAyahData;
    if (ayahData == null) return;
    final strictness = ref.read(evalStrictnessProvider);
    setState(() => _isEvaluatingWithAi = true);
    try {
      // Offload sequence alignment and Tajweed analysis to background isolate
      final result = await compute(computeRecitationEvaluation, {
        'surahNumber': ayahData.surahNumber,
        'ayahNumber': ayahData.numberInSurah,
        'canonicalAyahText': ayahData.text,
        'spokenTranscript': transcript,
        'tajweedMarkup': ayahData.tajweed,
        'strictnessIndex': strictness.index,
      });

      if (!mounted || session != _session) return;
      setState(() {
        _aiEvaluationError = null;
        _evaluationResult = result;
        _isEvaluatingWithAi = false;
      });

      await _saveResult(result, ayahData);
    } catch (e, st) {
      debugPrint('_evaluateBuiltInSpeech compute/save error: $e\n$st');
      if (!mounted || session != _session) return;
      setState(() {
        _isEvaluatingWithAi = false;
        _aiEvaluationError = 'تعذر مقارنة التلاوة بالنص القرآني. يرجى المحاولة مجدداً.';
      });
    }
  }

  Future<void> _evaluateWithGemini() async {
    final session = _session;
    final ayahData = _currentAyahData;
    if (_recordedFilePath == null || ayahData == null) return;

    if (_recordDurationMs < 800 && _recordSeconds < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('التسجيل قصير جداً. يرجى إعادة التلاوة بوضوح لمدة ثانية على الأقل.')),
      );
      return;
    }

    setState(() {
      _isEvaluatingWithAi = true;
      _evaluatingLabel = 'جاري تحليل التلاوة صوتياً عبر Gemini AI...';
      _aiEvaluationError = null;
    });

    final geminiService = ref.read(geminiRecitationServiceProvider);
    final strictness = ref.read(evalStrictnessProvider);

    try {
      final result = await geminiService.evaluateRecitation(
        audioFile: File(_recordedFilePath!),
        surahNumber: ayahData.surahNumber,
        ayahNumber: ayahData.numberInSurah,
        surahName: ayahData.surahName,
        canonicalAyahText: ayahData.text,
        audioDurationSeconds: _recordSeconds,
        audioDurationMs: _recordDurationMs,
        tajweedMarkup: ayahData.tajweed,
        strictness: strictness,
      );

      if (!mounted || session != _session) return;
      setState(() {
        _evaluationResult = result;
        _isEvaluatingWithAi = false;
      });

      await _saveResult(result, ayahData);
    } catch (e) {
      if (mounted && session == _session) {
        setState(() {
          _aiEvaluationError = e.toString();
          _isEvaluatingWithAi = false;
        });
      }
    }
  }

  Future<void> _saveResult(RecitationEvaluationResult result, Ayah verse) async {
    if (!result.canSave || result.surahNumber != verse.surahNumber ||
        result.ayahNumber != verse.numberInSurah) {
      return;
    }
    await ref.read(userProgressProvider.notifier).recordPracticeResult(
      surahNumber: result.surahNumber,
      ayahNumber: result.ayahNumber,
      surahName: verse.surahName,
      score: result.totalScore,
      notes: result.summaryFeedback,
    );
  }

  Future<void> _playReferenceAudio() => _playClip(reference: true);
  Future<void> _playUserAudio() => _playClip(reference: false);

  Future<void> _playClip({required bool reference}) async {
    final verse = _currentAyahData;
    final recording = _recordedFilePath;
    if (verse == null || _isRecording || _transitioning || (!reference && recording == null)) return;
    final audio = ref.read(quranAudioProvider.notifier);
    _audio = audio;
    final request = ++_clip;
    final cancel = reference ? _isPlayingReference : _isPlayingUserAudio;
    setState(() {
      _isPlayingReference = reference && !cancel;
      _isPlayingUserAudio = !reference && !cancel;
    });
    try {
      await audio.stopClip(this);
      if (cancel || !mounted || request != _clip) return;
      final title = 'سورة ${verse.surahName} • آية ${verse.numberInSurah}';
      if (!reference) {
        await audio.playClip(this, AudioSource.file(recording!,
          tag: MediaItem(id: 'user_${verse.number}', title: title, artist: 'تسجيلك')));
        return;
      }

      final reciter = ref.read(quranAudioProvider).reciter ??
          ref.read(quranDataProvider).reciters.firstOrNull;
      if (reciter == null) throw StateError('Missing reciter');
      final media = MediaItem(id: '${reciter.id}_${verse.number}',
        title: title, artist: reciter.name);
      final downloads = ref.read(audioDownloadServiceProvider);
      final candidates = reciter.getCandidateAudioUrls(verse.surahNumber,
          verse.numberInSurah, globalAyahNumber: verse.number);
      for (final url in candidates) {
        final file = await downloads.cacheAyahAudioOnTheFly(
          reciter.id, verse.surahNumber, verse.numberInSurah, url);
        if (!mounted || request != _clip) return;
        if (file == null) continue;
        await audio.playClip(this, AudioSource.file(file.path, tag: media));
        return;
      }
      await audio.playClip(this, AudioSource.uri(Uri.parse(candidates.first), tag: media));
    } catch (_) {
      if (mounted && request == _clip) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          reference ? 'تعذّر تشغيل تلاوة القارئ المحدد.' : 'تعذّر تشغيل التسجيل.')));
      }
    } finally {
      if (mounted && request == _clip) {
        setState(() {
          _isPlayingReference = false;
          _isPlayingUserAudio = false;
        });
      }
    }
  }

  void _previousAyah() {
    final quranData = ref.read(quranDataProvider);
    if (_selectedAyah > 1) {
      setState(() => _selectedAyah--);
      _loadCurrentAyah();
    } else if (_selectedSurah > 1) {
      final prevSurah = quranData.getSurahByNumber(_selectedSurah - 1);
      setState(() {
        _selectedSurah--;
        _selectedAyah = prevSurah?.numberOfAyahs ?? 1;
      });
      _loadCurrentAyah();
    }
  }

  void _nextAyah() {
    final quranData = ref.read(quranDataProvider);
    final surah = quranData.getSurahByNumber(_selectedSurah);
    final maxAyahs = surah?.numberOfAyahs ?? 7;

    if (_selectedAyah < maxAyahs) {
      setState(() => _selectedAyah++);
      _loadCurrentAyah();
    } else if (_selectedSurah < 114) {
      setState(() {
        _selectedSurah++;
        _selectedAyah = 1;
      });
      _loadCurrentAyah();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _audio?.stopClip(this);
    _recordingService.dispose();
    _speechService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quranData = ref.watch(quranDataProvider);
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAudioFile = _recordedFilePath != null && (_recordDurationMs >= 800 || _recordSeconds >= 1);
    final showResultsSection = _hasCompletedSession || hasAudioFile;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hPad = ResponsiveContainer.adaptiveHorizontalPadding(screenWidth);
    final isLandscapeSplit = ResponsiveContainer.isDesktopWidth(screenWidth);

    final hasTajweedGuide = !_isTextMasked &&
        _currentAyahData?.tajweed != null &&
        _currentAyahData!.tajweed!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: BrandEmblemButton(size: 32)),
        title: const Text('استوديو التسميع بالتجويد'),
        actions: [
          IconButton(
            tooltip: 'اختيار السورة والآية',
            icon: const Icon(Icons.tune),
            onPressed: _busy ? null : () => _showAyahPicker(context, quranData),
          ),
        ],
      ),
      body: _isLoadingAyah
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : _currentAyahData == null
              ? Center(child: TextButton.icon(
                  onPressed: _loadCurrentAyah,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تعذّر تحميل الآية. إعادة المحاولة'),
                ))
          : (isLandscapeSplit
              ? ResponsiveContainer(
                  maxWidth: 1080,
                  applyAdaptiveHorizontalPadding: false,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Side 1: Level selector, Ayah card, and evaluation results
                        Expanded(
                          flex: 6,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(bottom: 90),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildStudioToolbar(settings, isDark),
                                const SizedBox(height: 12),
                                _buildAyahHeaderCard(settings, isDark),
                                const SizedBox(height: 14),
                                if (showResultsSection) ...[
                                  if (hasAudioFile) ...[
                                    _buildComparisonSection(isDark),
                                    const SizedBox(height: 16),
                                  ],
                                  _buildRecitationCorrectionCard(isDark),
                                  const SizedBox(height: 20),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        // Side 2: Microphone recording button immediately accessible + reference & Tajweed guide
                        Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(bottom: 90),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildRecordingCenter(isDark),
                                const SizedBox(height: 14),
                                _buildReferenceAudioTile(isDark),
                                if (hasTajweedGuide) ...[
                                  const SizedBox(height: 14),
                                  _buildExpectedTajweedGuide(_currentAyahData!.tajweed!, isDark),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ResponsiveContainer(
                  maxWidth: 680,
                  applyAdaptiveHorizontalPadding: false,
                  child: ListView(
                    padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                    children: [
                      // Strictness Selector
                      _buildStudioToolbar(settings, isDark),
                      const SizedBox(height: 12),

                      // Ayah Header Card (with prev/next & optional Tajweed colors)
                      _buildAyahHeaderCard(settings, isDark),
                      const SizedBox(height: 14),

                      // Expected Tajweed Guide for this Ayah (hidden when Ayah is masked!)
                      if (hasTajweedGuide) ...[
                        _buildExpectedTajweedGuide(_currentAyahData!.tajweed!, isDark),
                        const SizedBox(height: 14),
                      ],

                      // Recording Center Section (with built-in Tarteel Quran engine ready out-of-the-box)
                      _buildRecordingCenter(isDark),
                      const SizedBox(height: 16),

                      // Post-Recording Actions & Dedicated Real Correction Card
                      if (showResultsSection) ...[
                        if (hasAudioFile) ...[
                          _buildComparisonSection(isDark),
                          const SizedBox(height: 16),
                        ],
                        _buildRecitationCorrectionCard(isDark),
                        const SizedBox(height: 20),
                      ],

                      // Reference Audio Direct Control
                      _buildReferenceAudioTile(isDark),
                      const SizedBox(height: 90),
                    ],
                  ),
                )),
    );
  }

  Widget _buildStudioToolbar(SettingsState settings, bool isDark) {
    return RecitationLevelSelectorCard(
      selectedLevel: settings.evalStrictness,
      isDark: isDark,
      onSelectLevel: (level) {
        ref.read(settingsProvider.notifier).setEvalStrictness(level);
      },
    );
  }

  Widget _buildAyahHeaderCard(SettingsState settings, bool isDark) {
    final ayah = _currentAyahData;
    if (ayah == null) return const SizedBox.shrink();

    final tajweedColors = settings.tajweedColorsEnabled;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.adaptiveMushafPaper(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'الآية السابقة',
                icon: const Icon(Icons.chevron_left, size: 22),
                visualDensity: VisualDensity.compact,
                onPressed: _busy || (_selectedSurah == 1 && _selectedAyah == 1) ? null : _previousAyah,
              ),
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'سورة ${ayah.surahName} • آية ${ayah.numberInSurah}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'الآية التالية',
                icon: const Icon(Icons.chevron_right, size: 22),
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : _nextAyah,
              ),
              IconButton(
                icon: Icon(
                  _isTextMasked ? Icons.visibility_off : Icons.visibility,
                  color: AppColors.gold,
                  size: 20,
                ),
                tooltip: _isTextMasked ? 'إظهار نص الآية' : 'إخفاء نص الآية لاختبار الحفظ',
                onPressed: () {
                  setState(() => _isTextMasked = !_isTextMasked);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () {
              if (_isTextMasked) {
                setState(() => _isTextMasked = false);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: _isTextMasked ? AppColors.gold.withValues(alpha: 0.08) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: _isTextMasked ? Border.all(color: AppColors.gold.withValues(alpha: 0.3)) : null,
              ),
              child: _isTextMasked
                  ? Column(
                      children: [
                        const Icon(Icons.touch_app, color: AppColors.gold, size: 28),
                        const SizedBox(height: 6),
                        const Text(
                          'نص الآية مخفي لاختبار حفظك عن ظهر قلب',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.gold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'اتلُ من حفظك، ثم اضغط هنا لكشف الآية والتأكد من صحتها',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.adaptiveSecondaryText(isDark)),
                        ),
                      ],
                    )
                  : Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '﴿ ',
                            style: TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 22,
                              height: 2.2,
                              color: AppColors.adaptivePrimaryText(isDark),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          ...TajweedParser.buildTextSpans(
                            tajweedText: ayah.tajweed,
                            fallbackPlainText: ayah.text,
                            enableColors: tajweedColors,
                            isDark: isDark,
                            baseStyle: TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 22,
                              height: 2.2,
                              color: AppColors.adaptivePrimaryText(isDark),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextSpan(
                            text: ' ﴾',
                            style: TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 22,
                              height: 2.2,
                              color: AppColors.adaptivePrimaryText(isDark),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpectedTajweedGuide(String tajweedMarkup, bool isDark) {
    final spots = TajweedParser.extractWordRules(tajweedMarkup);
    if (spots.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.gold.withValues(alpha: 0.28)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: const Icon(Icons.auto_awesome, color: AppColors.gold, size: 20),
          title: const Text(
            'أحكام التجويد المطلوبة في هذه الآية',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: Text(
            '${spots.length} مواضع تجويدية للتدريب',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.adaptiveSecondaryText(isDark)),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: spots.map((s) {
            final col = s.rule.colorForTheme(isDark);
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : AppColors.creamPaper,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: col.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: col.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      s.word,
                      style: TextStyle(fontFamily: 'AmiriQuran', fontSize: 15, fontWeight: FontWeight.bold, color: col),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.rule.title, style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold, color: col)),
                        Text(s.rule.explanation, style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: AppColors.adaptiveSecondaryText(isDark))),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildRecordingCenter(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.adaptiveCardBackground(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _isRecording ? Colors.red : AppColors.adaptiveBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            _isRecording
                ? 'جاري الاستماع لتلاوتك الآن... (اضغط للإيقاف والتصحيح)'
                : (_hasCompletedSession ? 'تمت معالجة التلاوة بنجاح' : 'اضغط على الميكروفون وابدأ التسميع'),
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: _isRecording ? Colors.red : AppColors.adaptivePrimaryText(isDark),
            ),
          ),
          const SizedBox(height: 14),

          ScaleTransition(
            scale: Tween<double>(begin: 1.0, end: 1.15).animate(
              CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
            ),
            child: TactilePressWrapper(
              pressedScale: 0.93,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: _isRecording
                      ? const LinearGradient(
                          colors: [Color(0xFFE53935), Color(0xFFB71C1C)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        )
                      : AppColors.vibrantEmeraldGradient,
                  border: Border.all(
                    color: _isRecording
                        ? const Color(0xFFFFCDD2)
                        : AppColors.vibrantGoldStart,
                    width: 2.4,
                  ),
                  boxShadow: _isRecording
                      ? [
                          BoxShadow(
                            color: Colors.red.withValues(alpha: 0.45),
                            blurRadius: 20,
                            spreadRadius: 4,
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: AppColors.vibrantEmeraldStart.withValues(alpha: 0.42),
                            blurRadius: 18,
                            spreadRadius: 3,
                            offset: const Offset(0, 4),
                          ),
                          BoxShadow(
                            color: AppColors.vibrantGoldStart.withValues(alpha: 0.25),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ],
                ),
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    splashColor: AppColors.accentGoldLight.withValues(alpha: 0.30),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _toggleRecording();
                    },
                    child: Center(
                      child: Icon(
                        _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                        color: _isRecording ? Colors.white : AppColors.accentGoldLight,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (_isRecording) ...[
            Text(
              '${(_recordSeconds ~/ 60).toString().padLeft(2, '0')}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
            if (_liveTranscript.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'ما يُسمع الآن: $_liveTranscript',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 17,
                    color: AppColors.adaptivePrimaryText(isDark),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildComparisonSection(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF18241F) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.compare_arrows, color: AppColors.gold, size: 20),
              SizedBox(width: 8),
              Text(
                'استمع وقارن التلاوة',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isPlayingUserAudio ? Colors.blue[700] : Colors.blueGrey[800],
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(_isPlayingUserAudio ? Icons.pause : Icons.play_arrow),
                  label: const Text('صوتك أنت', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  onPressed: _playUserAudio,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isPlayingReference ? AppColors.gold : AppColors.deepEmerald,
                    foregroundColor: _isPlayingReference ? AppColors.deepEmerald : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(_isPlayingReference ? Icons.pause : Icons.volume_up),
                  label: const Text('تلاوة الشيخ', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  onPressed: _playReferenceAudio,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecitationCorrectionCard(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.adaptiveCardBackground(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _evaluationResult != null
              ? (_evaluationResult!.status == RecitationStatus.matched
                  ? Colors.green.withValues(alpha: 0.6)
                  : (_evaluationResult!.status == RecitationStatus.hasMistakes
                      ? Colors.orange.withValues(alpha: 0.7)
                      : AppColors.gold.withValues(alpha: 0.5)))
              : AppColors.gold.withValues(alpha: 0.4),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.spellcheck, color: AppColors.gold, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نتيجة التسميع',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                    Text(
                      'مطابقة الكلمات وإرشادات المراجعة',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.adaptiveSecondaryText(isDark)),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إعدادات مفتاح Gemini API',
                icon: const Icon(Icons.vpn_key_outlined, color: AppColors.gold, size: 20),
                onPressed: () => _showApiKeyInputDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_isEvaluatingWithAi) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  const CircularProgressIndicator(color: AppColors.gold),
                  const SizedBox(height: 16),
                  Text(
                    _evaluatingLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'مراجعة الحفظ والتشكيل ومخارج الحروف والمدود والقلقلة والغنن',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.adaptiveSecondaryText(isDark)),
                  ),
                ],
              ),
            ),
          ] else if (_aiEvaluationError != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تعذّر التحليل الصوتي المباشر',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _aiEvaluationError!,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5, color: isDark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.deepEmerald,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.mic, size: 16),
                        label: const Text('إعادة التسميع', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                        onPressed: _toggleRecording,
                      ),
                      if (!_isUsingSpeechMode && !_isWhisperReady)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.gold,
                            side: const BorderSide(color: AppColors.gold),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.vpn_key, size: 16),
                          label: const Text('تحديث المفتاح', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                          onPressed: () => _showApiKeyInputDialog(context),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ] else if (_evaluationResult != null) ...[
            RecitationBreakdown(
              result: _evaluationResult!,
              isPlayingReference: _isPlayingReference,
              onReference: _playReferenceAudio,
              onNext: _busy ? null : _nextAyah,
              onRetry: _toggleRecording,
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  const Text(
                    'تم تسجيل صوتك. اضغط أدناه لمراجعة التلاوة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepEmerald,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.auto_awesome, color: AppColors.gold, size: 18),
                    label: const Text(
                      'مراجعة التلاوة',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    onPressed: _reEvaluateCurrentRecording,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showApiKeyInputDialog(BuildContext context) async {
    final existing = await GeminiRecitationService.getEffectiveApiKey();
    if (!context.mounted) return;
    final controller = TextEditingController(text: existing);
    bool isValidating = false;
    String? errorMsg;

    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.vpn_key, color: AppColors.gold),
                SizedBox(width: 8),
                Expanded(
                  child: Text('مفتاح Gemini API للتصحيح بالتجويد', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'أدخل مفتاح Google Gemini API المجاني (من aistudio.google.com/apikey) لتفعيل تصحيح التلاوة والتشكيل وأحكام التجويد:',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      hintText: 'ألصق المفتاح هنا (AIzaSy...)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(errorMsg!, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.red)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepEmerald,
                  foregroundColor: Colors.white,
                ),
                onPressed: isValidating
                    ? null
                    : () async {
                        final key = controller.text.trim();
                        if (key.isEmpty) return;
                        setDialogState(() {
                          isValidating = true;
                          errorMsg = null;
                        });
                        final validation = await ref.read(geminiRecitationServiceProvider).validateApiKey(key);
                        if (!validation.valid) {
                          if (context.mounted) {
                            setDialogState(() {
                              isValidating = false;
                              errorMsg = validation.message;
                            });
                          }
                          return;
                        }
                        await GeminiRecitationService.saveApiKey(key);
                        if (validation.detectedModel != null) {
                          await ref.read(settingsProvider.notifier).setGeminiModel(validation.detectedModel!);
                        }
                        await ref.read(settingsProvider.notifier).refreshGeminiKeyStatus();

                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text(validation.message)),
                          );
                          if (_recordedFilePath != null && (_recordDurationMs >= 800 || _recordSeconds >= 1)) {
                            _evaluateWithGemini();
                          }
                        }
                      },
                child: isValidating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('حفظ وتحقق وتفعيل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildReferenceAudioTile(bool isDark) {
    return ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.adaptiveBorder(isDark)),
      ),
      leading: CircleAvatar(
        backgroundColor: AppColors.gold.withValues(alpha: 0.15),
        child: const Icon(Icons.hearing, color: AppColors.gold),
      ),
      title: const Text('الاستماع للقارئ المعتمد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
      subtitle: const Text('استمع للنطق الصحيح والمخارج وأحكام التجويد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
      trailing: IconButton(
        icon: Icon(
          _isPlayingReference ? Icons.pause_circle_filled : Icons.play_circle_fill,
          size: 32,
          color: AppColors.adaptiveHeading(isDark),
        ),
        onPressed: _playReferenceAudio,
      ),
    );
  }

  void _showAyahPicker(BuildContext context, QuranDataState quranData) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Text(
                        'اختر السورة والآية للتسميع',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      Text(
                        '${quranData.surahs.length} سورة',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.gold, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: quranData.surahs.length,
                    itemBuilder: (context, index) {
                      final s = quranData.surahs[index];
                      final isSelected = s.number == _selectedSurah;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isSelected ? AppColors.gold : AppColors.gold.withValues(alpha: 0.15),
                          child: Text(
                            '${s.number}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : AppColors.adaptiveHeading(isDark),
                            ),
                          ),
                        ),
                        title: Text('سورة ${s.name}', style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold, fontSize: 16)),
                        subtitle: Text('${s.numberOfAyahs} آيات • ${s.revelationType}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isSelected)
                              Text('الآية $_selectedAyah', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: AppColors.gold)),
                            const Icon(Icons.chevron_left),
                          ],
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _showAyahNumberDialog(context, s);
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
    );
  }

  void _showAyahNumberDialog(BuildContext context, Surah surah) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'سورة ${surah.name} - اختر رقم الآية',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: surah.numberOfAyahs,
              itemBuilder: (c, idx) {
                final ayahNum = idx + 1;
                final isCurrent = surah.number == _selectedSurah && ayahNum == _selectedAyah;
                return InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _selectedSurah = surah.number;
                      _selectedAyah = ayahNum;
                    });
                    _loadCurrentAyah();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isCurrent ? AppColors.gold : AppColors.gold.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isCurrent ? AppColors.gold : AppColors.gold.withValues(alpha: 0.3),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$ayahNum',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        color: isCurrent ? Colors.white : AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        );
      },
    );
  }
}
