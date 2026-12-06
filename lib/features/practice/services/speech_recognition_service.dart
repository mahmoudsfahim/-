import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class SpeechRecognitionService {
  final SpeechToText _speech = SpeechToText();
  bool _isInitialized = false;
  bool _isListening = false;
  bool _isLanguagePackMissing = false;
  String _selectedLocaleId = 'ar';
  String _latestTranscript = '';
  double _lastConfidence = 0.0;
  String? _lastError;

  Timer? _tickTimer;
  int _secondsListened = 0;
  DateTime? _startedAt;
  int _lastDurationMs = 0;

  bool get isListening => _isListening;
  bool get isInitialized => _isInitialized;
  bool get isLanguagePackMissing => _isLanguagePackMissing;
  String get latestTranscript => _latestTranscript;
  double get lastConfidence => _lastConfidence;
  String? get lastError => _lastError;
  int get secondsListened => _secondsListened;
  int get lastDurationMs => _lastDurationMs;
  String get selectedLocaleId => _selectedLocaleId;

  Future<bool> initialize({
    Function(bool listening)? onListeningChanged,
    Function(String errorMessage)? onError,
  }) async {
    if (_isInitialized && _speech.isAvailable) return true;

    try {
      // Avoid androidIntentLookup because ColorOS/Oppo/Xiaomi ROMs often expose
      // restricted OEM RecognitionServices lacking Arabic speech packs.
      final available = await _speech.initialize(
        options: [
          SpeechToText.androidNoBluetooth,
        ],
        onStatus: (status) {
          if (kDebugMode) print('SpeechToText status: $status');
          if (status == 'listening') {
            _isListening = true;
            onListeningChanged?.call(true);
          } else if (status == 'done' || status == 'notListening') {
            _isListening = false;
            _tickTimer?.cancel();
            if (_startedAt != null) {
              _lastDurationMs = DateTime.now().difference(_startedAt!).inMilliseconds;
              _startedAt = null;
            }
            onListeningChanged?.call(false);
          }
        },
        onError: (SpeechRecognitionError err) {
          if (kDebugMode) print('SpeechToText error: ${err.errorMsg} (${err.permanent})');
          final lower = err.errorMsg.toLowerCase();
          if (lower.contains('language')) {
            _isLanguagePackMissing = true;
          }
          _lastError = _translateError(err.errorMsg);
          if (err.permanent) {
            _isListening = false;
            _tickTimer?.cancel();
            onListeningChanged?.call(false);
          }
          onError?.call(_lastError!);
        },
      );

      _isInitialized = available;
      if (available) {
        await _pickBestArabicLocale();
      }
      return available;
    } catch (e) {
      _lastError = 'تعذر تهيئة محرك التعرف على الكلام: $e';
      _isInitialized = false;
      return false;
    }
  }

  Future<void> _pickBestArabicLocale() async {
    try {
      final locales = await _speech.locales();
      const preferred = ['ar', 'ar-EG', 'ar_EG', 'ar-SA', 'ar_SA', 'ar-AE', 'ar_AE'];
      for (final p in preferred) {
        final found = locales.where((l) => l.localeId.toLowerCase() == p.toLowerCase()).firstOrNull;
        if (found != null) {
          _selectedLocaleId = found.localeId.replaceAll('_', '-');
          return;
        }
      }
      final anyAr = locales.where((l) => l.localeId.toLowerCase().startsWith('ar')).firstOrNull;
      if (anyAr != null) {
        _selectedLocaleId = anyAr.localeId.replaceAll('_', '-');
      } else {
        // Generic Arabic falls back cleanly on Google Speech even when locales() omits variants
        _selectedLocaleId = 'ar';
      }
    } catch (_) {
      _selectedLocaleId = 'ar';
    }
  }

  String _translateError(String code) {
    final c = code.toLowerCase();
    if (c.contains('permission')) {
      return 'يرجى منح إذن الميكروفون للاستماع لتلاوتك.';
    }
    if (c.contains('network')) {
      return 'تعذر الاتصال بخدمة التعرف على الكلام. يُفضل تفعيل المصحح القرآني المدمج للعمل بدون إنترنت.';
    }
    if (c.contains('no_match') || c.contains('speech_timeout')) {
      return 'لم يُسمع صوت واضح للآية. تحدّث بوضوح بالقرب من الميكروفون.';
    }
    if (c.contains('language')) {
      return 'حزمة اللغة العربية للتعرف على الكلام غير مثبتة في إعدادات هذا الهاتف.';
    }
    return 'تنبيه التعرف الصوتي: $code';
  }

  Future<bool> startListening({
    required Function(String transcript, bool isFinal) onResult,
    Function(int seconds)? onTick,
    Function(double level)? onSoundLevel,
    Function(bool listening)? onListeningChanged,
    Function(String error)? onError,
  }) async {
    _lastError = null;
    _latestTranscript = '';
    _lastConfidence = 0.0;
    _isLanguagePackMissing = false;

    final ready = await initialize(
      onListeningChanged: onListeningChanged,
      onError: onError,
    );
    if (!ready) {
      _isLanguagePackMissing = true;
      _lastError ??= 'خدمة التعرف على الكلام غير متاحة في نظام هذا الهاتف.';
      return false;
    }

    try {
      _secondsListened = 0;
      _lastDurationMs = 0;
      _startedAt = DateTime.now();

      _tickTimer?.cancel();
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _secondsListened++;
        onTick?.call(_secondsListened);
      });

      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: _selectedLocaleId,
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 6),
        ),
        onSoundLevelChange: onSoundLevel,
        onResult: (SpeechRecognitionResult res) {
          final words = res.recognizedWords.trim();
          if (words.isNotEmpty) {
            _latestTranscript = words;
          }
          if (res.hasConfidenceRating && res.confidence > 0) {
            _lastConfidence = res.confidence;
          }
          onResult(_latestTranscript, res.finalResult);
        },
      );

      _isListening = true;
      onListeningChanged?.call(true);
      return true;
    } catch (e) {
      _tickTimer?.cancel();
      _isListening = false;
      _lastError = 'تعذر بدء الاستماع الصوتي: $e';
      return false;
    }
  }

  Future<String> stopListening() async {
    _tickTimer?.cancel();
    if (_startedAt != null) {
      _lastDurationMs = DateTime.now().difference(_startedAt!).inMilliseconds;
      _secondsListened = (_lastDurationMs / 1000.0).ceil();
      _startedAt = null;
    }
    if (_speech.isListening) {
      await _speech.stop();
      await Future.delayed(const Duration(milliseconds: 350));
    }
    _isListening = false;
    return _latestTranscript;
  }

  void dispose() {
    _tickTimer?.cancel();
    if (_speech.isListening) {
      try {
        _speech.cancel();
      } catch (_) {}
    }
  }
}
