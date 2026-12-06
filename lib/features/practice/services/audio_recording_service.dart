import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

class AudioRecordingService {
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _currentFilePath;
  Timer? _timer;
  int _secondsRecorded = 0;
  DateTime? _recordingStartedAt;
  int _lastDurationMs = 0;

  bool get isRecording => _isRecording;
  String? get currentFilePath => _currentFilePath;
  int get secondsRecorded => _secondsRecorded;
  int get lastDurationMs => _lastDurationMs;

  /// Check current microphone permission status
  Future<PermissionStatus> getPermissionStatus() async {
    return await Permission.microphone.status;
  }

  /// Request microphone permission
  Future<bool> requestPermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  /// Start recording uncompressed 16kHz Mono WAV to temporary directory
  /// (crystal clear speech quality for Arabic consonants, vowels & Tajweed ghunnah/qalqalah)
  Future<bool> startRecording({Function(int seconds)? onTick}) async {
    final status = await Permission.microphone.status;
    if (!status.isGranted) {
      final granted = await requestPermission();
      if (!granted) return false;
    }

    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/tasmee_rec_${DateTime.now().millisecondsSinceEpoch}.wav';

      const config = RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 256000,
      );

      await _audioRecorder.start(config, path: path);
      _isRecording = true;
      _currentFilePath = path;
      _secondsRecorded = 0;
      _lastDurationMs = 0;
      _recordingStartedAt = DateTime.now();

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        _secondsRecorded++;
        onTick?.call(_secondsRecorded);
      });

      return true;
    } catch (e) {
      if (kDebugMode) print('Error starting WAV recording: $e');
      _isRecording = false;
      return false;
    }
  }

  /// Stop recording and return the saved audio path
  Future<String?> stopRecording() async {
    _timer?.cancel();
    if (!_isRecording) return _currentFilePath;

    if (_recordingStartedAt != null) {
      _lastDurationMs = DateTime.now().difference(_recordingStartedAt!).inMilliseconds;
      _secondsRecorded = (_lastDurationMs / 1000.0).ceil();
    }
    _recordingStartedAt = null;

    try {
      final path = await _audioRecorder.stop();
      _isRecording = false;
      _currentFilePath = path ?? _currentFilePath;
      return _currentFilePath;
    } catch (e, st) {
      debugPrint('Error stopping recording: $e\n$st');
      _isRecording = false;
      return null;
    }
  }

  /// Safely stops and releases the underlying recorder before navigation or disposal.
  Future<void> stopAndRelease() async {
    _timer?.cancel();
    _recordingStartedAt = null;
    if (_isRecording) {
      _isRecording = false;
      try {
        await _audioRecorder.stop();
      } catch (e) {
        debugPrint('AudioRecordingService stopAndRelease stop error: $e');
      }
    }
  }

  void dispose() {
    _timer?.cancel();
    _recordingStartedAt = null;
    if (_isRecording) {
      _isRecording = false;
      try {
        _audioRecorder.stop();
      } catch (e) {
        debugPrint('AudioRecordingService dispose stop error: $e');
      }
    }
    try {
      _audioRecorder.dispose();
    } catch (e) {
      debugPrint('AudioRecordingService dispose error: $e');
    }
  }
}
