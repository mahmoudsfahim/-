import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/admin_auth_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/audio_download_service.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/hijri_calendar_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_update_dialog.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../jannah/data/jannah_overlay_service.dart';
import '../../mushaf/data/qcf_font_service.dart';
import '../../practice/domain/models/evaluation_models.dart';
import '../../practice/services/gemini_recitation_service.dart';

// Persisted settings state
class SettingsState {
  final ThemeMode themeMode;
  final String selectedReciterId;
  final double quranFontSize;
  final bool tajweedColorsEnabled;
  final bool dailyReminderEnabled;
  final TimeOfDay reminderTime;
  final int dailyGoalPages;
  final EvaluationStrictness evalStrictness;
  final String geminiModel;
  final bool hasGeminiKey;
  final int hijriDayOffset;
  final bool rajabNotificationEnabled;

  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.selectedReciterId = 'husary',
    this.quranFontSize = 20.5,
    this.tajweedColorsEnabled = true,
    this.dailyReminderEnabled = false,
    this.reminderTime = const TimeOfDay(hour: 20, minute: 0),
    this.dailyGoalPages = 4,
    this.evalStrictness = EvaluationStrictness.intermediate,
    this.geminiModel = 'gemini-3.8-flash',
    this.hasGeminiKey = false,
    this.hijriDayOffset = 0,
    this.rajabNotificationEnabled = false,
  });

  SettingsState copyWith({
    ThemeMode? themeMode,
    String? selectedReciterId,
    double? quranFontSize,
    bool? tajweedColorsEnabled,
    bool? dailyReminderEnabled,
    TimeOfDay? reminderTime,
    int? dailyGoalPages,
    EvaluationStrictness? evalStrictness,
    String? geminiModel,
    bool? hasGeminiKey,
    int? hijriDayOffset,
    bool? rajabNotificationEnabled,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      selectedReciterId: selectedReciterId ?? this.selectedReciterId,
      quranFontSize: quranFontSize ?? this.quranFontSize,
      tajweedColorsEnabled: tajweedColorsEnabled ?? this.tajweedColorsEnabled,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      dailyGoalPages: dailyGoalPages ?? this.dailyGoalPages,
      evalStrictness: evalStrictness ?? this.evalStrictness,
      geminiModel: geminiModel ?? this.geminiModel,
      hasGeminiKey: hasGeminiKey ?? this.hasGeminiKey,
      hijriDayOffset: hijriDayOffset ?? this.hijriDayOffset,
      rajabNotificationEnabled: rajabNotificationEnabled ?? this.rajabNotificationEnabled,
    );
  }
}

class SettingsNotifier extends StateNotifier<SettingsState> {
  SharedPreferences? _prefs;

  SettingsNotifier() : super(const SettingsState()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    _prefs = await SharedPreferences.getInstance();
    final themeIndex = _prefs?.getInt('setting_theme_mode') ?? ThemeMode.system.index;
    final reciter =
        _prefs?.getString('setting_reciter_id') ??
        _prefs?.getString('selected_reciter_id') ??
        'husary';
    final fontSize = (_prefs?.getDouble('setting_font_size') ?? 20.5).clamp(16.0, 30.0);
    final tajweedColors = _prefs?.getBool('setting_tajweed_colors') ?? true;
    final reminderOn = _prefs?.getBool('setting_reminder_enabled') ?? false;
    final rHour = _prefs?.getInt('setting_reminder_hour') ?? 20;
    final rMinute = _prefs?.getInt('setting_reminder_minute') ?? 0;
    final goal = _prefs?.getInt('setting_daily_goal') ?? _prefs?.getInt('jood_daily_goal') ?? 4;
    final strictnessStr = _prefs?.getString('setting_eval_strictness');
    final strictness = EvaluationStrictnessInfo.fromStorageKey(strictnessStr);
    final model = await GeminiRecitationService.getSelectedModel();
    final hasKey = await GeminiRecitationService.isKeyAvailable();
    final hijriOffset = (_prefs?.getInt('setting_hijri_day_offset') ?? 0).clamp(-2, 2);
    final rajabNotif = _prefs?.getBool('setting_rajab_notification_enabled') ?? false;

    state = SettingsState(
      themeMode: ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)],
      selectedReciterId: reciter,
      quranFontSize: fontSize.clamp(18.0, 34.0),
      tajweedColorsEnabled: tajweedColors,
      dailyReminderEnabled: reminderOn,
      reminderTime: TimeOfDay(hour: rHour, minute: rMinute),
      dailyGoalPages: goal,
      evalStrictness: strictness,
      geminiModel: model,
      hasGeminiKey: hasKey,
      hijriDayOffset: hijriOffset,
      rajabNotificationEnabled: rajabNotif,
    );
  }

  Future<void> refreshGeminiKeyStatus() async {
    final hasKey = await GeminiRecitationService.isKeyAvailable();
    final model = await GeminiRecitationService.getSelectedModel();
    state = state.copyWith(hasGeminiKey: hasKey, geminiModel: model);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs?.setInt('setting_theme_mode', mode.index);
  }

  Future<void> setReciterId(String id) async {
    state = state.copyWith(selectedReciterId: id);
    await _prefs?.setString('setting_reciter_id', id);
    await _prefs?.setString('selected_reciter_id', id);
  }

  Future<void> setFontSize(double size) async {
    final clamped = size.clamp(16.0, 30.0);
    state = state.copyWith(quranFontSize: clamped);
    await _prefs?.setDouble('setting_font_size', clamped);
  }

  Future<void> setTajweedColorsEnabled(bool enabled) async {
    state = state.copyWith(tajweedColorsEnabled: enabled);
    await _prefs?.setBool('setting_tajweed_colors', enabled);
  }

  Future<bool> setDailyReminderEnabled(bool enabled) async {
    if (enabled) {
      final scheduled = await NotificationService.scheduleDailyReminder(
        hour: state.reminderTime.hour,
        minute: state.reminderTime.minute,
      );
      if (!scheduled) {
        state = state.copyWith(dailyReminderEnabled: false);
        await _prefs?.setBool('setting_reminder_enabled', false);
        return false;
      }
      state = state.copyWith(dailyReminderEnabled: true);
      await _prefs?.setBool('setting_reminder_enabled', true);
      return true;
    } else {
      state = state.copyWith(dailyReminderEnabled: false);
      await _prefs?.setBool('setting_reminder_enabled', false);
      await NotificationService.cancelDailyReminder();
      return true;
    }
  }

  Future<void> setReminderTime(TimeOfDay time) async {
    state = state.copyWith(reminderTime: time);
    await _prefs?.setInt('setting_reminder_hour', time.hour);
    await _prefs?.setInt('setting_reminder_minute', time.minute);
    if (state.dailyReminderEnabled) {
      await NotificationService.scheduleDailyReminder(
        hour: time.hour,
        minute: time.minute,
      );
    }
  }

  Future<void> setDailyGoal(int pages, WidgetRef? ref) async {
    state = state.copyWith(dailyGoalPages: pages);
    await _prefs?.setInt('setting_daily_goal', pages);
    await ref?.read(userProgressProvider.notifier).setDailyGoal(pages);
  }

  Future<void> setEvalStrictness(EvaluationStrictness mode) async {
    state = state.copyWith(evalStrictness: mode);
    await _prefs?.setString('setting_eval_strictness', mode.storageKey);
  }

  Future<void> setGeminiModel(String model) async {
    await GeminiRecitationService.saveSelectedModel(model);
    state = state.copyWith(geminiModel: model);
  }

  Future<void> setHijriDayOffset(int offset) async {
    final clamped = offset.clamp(-2, 2);
    state = state.copyWith(hijriDayOffset: clamped);
    await _prefs?.setInt('setting_hijri_day_offset', clamped);
    if (state.rajabNotificationEnabled) {
      await NotificationService.scheduleRajabNotification(
        dayOffset: clamped,
        promptPermission: false,
      );
    }
  }

  Future<bool> setRajabNotificationEnabled(bool enabled) async {
    if (enabled) {
      final ok = await NotificationService.scheduleRajabNotification(
        dayOffset: state.hijriDayOffset,
      );
      if (!ok) {
        state = state.copyWith(rajabNotificationEnabled: false);
        await _prefs?.setBool('setting_rajab_notification_enabled', false);
        return false;
      }
      state = state.copyWith(rajabNotificationEnabled: true);
      await _prefs?.setBool('setting_rajab_notification_enabled', true);
      return true;
    } else {
      state = state.copyWith(rajabNotificationEnabled: false);
      await _prefs?.setBool('setting_rajab_notification_enabled', false);
      await NotificationService.cancelRajabNotification();
      return true;
    }
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>((ref) {
  return SettingsNotifier();
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  return ref.watch(settingsProvider).themeMode;
});

final quranFontSizeProvider = Provider<double>((ref) {
  return ref.watch(settingsProvider).quranFontSize;
});

final tajweedColorsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(settingsProvider).tajweedColorsEnabled;
});

final evalStrictnessProvider = Provider<EvaluationStrictness>((ref) {
  return ref.watch(settingsProvider).evalStrictness;
});

final selectedReciterIdProvider = Provider<String>((ref) {
  return ref.watch(settingsProvider).selectedReciterId;
});

final hijriDayOffsetProvider = Provider<int>((ref) {
  return ref.watch(settingsProvider).hijriDayOffset;
});

final rajabNotificationEnabledProvider = Provider<bool>((ref) {
  return ref.watch(settingsProvider).rajabNotificationEnabled;
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _versionTapCount = 0;
  DateTime? _lastVersionTap;
  bool _isCheckingUpdates = false;
  late final Future<String> _installedVersionFuture;

  @override
  void initState() {
    super.initState();
    _installedVersionFuture =
        ref.read(appUpdateServiceProvider).getInstalledVersion();
  }

  Future<void> _handleCheckForUpdates() async {
    if (_isCheckingUpdates) return;
    setState(() => _isCheckingUpdates = true);
    try {
      await AppUpdateDialog.checkAndPrompt(
        contextResolver: () => mounted ? context : null,
        service: ref.read(appUpdateServiceProvider),
        userInitiated: true,
        onCheckFinished: () {
          if (mounted && _isCheckingUpdates) {
            setState(() => _isCheckingUpdates = false);
          }
        },
      );
    } finally {
      if (mounted && _isCheckingUpdates) {
        setState(() => _isCheckingUpdates = false);
      }
    }
  }

  void _handleVersionTap() {
    final now = DateTime.now();
    if (_lastVersionTap == null ||
        now.difference(_lastVersionTap!) > const Duration(seconds: 4)) {
      _versionTapCount = 0;
    }
    _lastVersionTap = now;
    _versionTapCount++;

    if (_versionTapCount >= 7) {
      _versionTapCount = 0;
      _showAdminLoginDialog(context);
    }
  }

  Future<void> _showAdminLoginDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    String? errorMsg;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.admin_panel_settings, color: AppColors.gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'دخول وضع المشرف (Admin)',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'أدخل رمز المشرف لتفعيل إعدادات الذكاء الاصطناعي وإدارة المحتوى:',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  hintText: 'PIN / Password',
                  errorText: errorMsg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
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
              onPressed: () async {
                final ok = await ref
                    .read(adminAuthProvider.notifier)
                    .loginAsAdmin(ctrl.text);
                if (!dialogCtx.mounted) return;
                if (ok) {
                  Navigator.pop(dialogCtx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم تفعيل وضع المشرف بنجاح'),
                    ),
                  );
                } else {
                  setModalState(() => errorMsg = 'رمز المشرف غير صحيح');
                }
              },
              child: const Text('تفعيل', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final isAdmin = ref.watch(adminAuthProvider);
    final quranData = ref.watch(quranDataProvider);
    final progress = ref.watch(userProgressProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final currentReciter = quranData.getReciterById(settings.selectedReciterId);
    final activeDailyGoal = progress.khatmaPlan.dailyGoal > 0
        ? progress.khatmaPlan.dailyGoal
        : settings.dailyGoalPages;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات والتفضيلات'),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 10),
            child: Center(child: BrandEmblemButton(size: 30)),
          ),
        ],
      ),
      body: ResponsiveContainer(
        maxWidth: 720,
        applyAdaptiveHorizontalPadding: false,
        child: ListView(
          padding: EdgeInsets.all(
            ResponsiveContainer.adaptiveHorizontalPadding(
              MediaQuery.sizeOf(context).width,
            ),
          ),
          children: [
          _buildSectionHeader('المظهر والقراءة بالمصحف'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('نمط المظهر (الثيم)', style: TextStyle(fontFamily: 'Cairo')),
                  trailing: DropdownButton<ThemeMode>(
                    value: settings.themeMode,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text('تلقائي حسب النظام', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text('فاتح (أخضر وذهبي)', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text('داكن ليلي', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) settingsNotifier.setThemeMode(val);
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.color_lens_outlined, color: AppColors.gold),
                  title: const Text('تلوين أحكام التجويد بالمصحف', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text(
                    'تمييز المدود والقلقلة والغنن والإخفاء والإدغام بالألوان',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                  ),
                  value: settings.tajweedColorsEnabled,
                  onChanged: (val) => settingsNotifier.setTajweedColorsEnabled(val),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.format_size),
                  title: Text(
                    'حجم خط الآيات بالمصحف (${settings.quranFontSize.toInt()} نقطة)',
                    style: const TextStyle(fontFamily: 'Cairo'),
                  ),
                  subtitle: Slider(
                    value: settings.quranFontSize.clamp(16.0, 30.0),
                    min: 16.0,
                    max: 30.0,
                    divisions: 7,
                    label: '${settings.quranFontSize.round()} نقطة',
                    onChanged: (val) {
                      settingsNotifier.setFontSize(val);
                    },
                  ),
                ),
                const Divider(height: 1),
                _buildQcfOfflineFontsTile(context, ref),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _buildSectionHeader('الهدف اليومي للختمة'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.track_changes, color: AppColors.gold, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'ورد القراءة اليومي (عدد الصفحات)',
                        style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [2, 4, 10, 20].map((goal) {
                      final isSel = activeDailyGoal == goal;
                      return ChoiceChip(
                        label: Text(
                          '$goal صفحات',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                            color: isSel ? AppColors.deepEmerald : null,
                          ),
                        ),
                        selected: isSel,
                        selectedColor: AppColors.gold,
                        onSelected: (val) {
                          if (val) settingsNotifier.setDailyGoal(goal, ref);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          _buildSectionHeader('التلاوة والصوتيات'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.record_voice_over),
                  title: const Text('القارئ الافتراضي', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: Text(
                    currentReciter?.name ?? 'الشيخ محمود خليل الحصري',
                    style: const TextStyle(fontFamily: 'Cairo', color: AppColors.gold, fontWeight: FontWeight.bold),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => _showReciterDialog(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.folder_delete_outlined),
                  title: const Text('إدارة الصوتيات المحمّلة', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text('حذف المقاطع الصوتية لتوفير مساحة الهاتف', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () async {
                    final mb = await ref.read(audioDownloadServiceProvider).getTotalAudioStorageMb();
                    if (!context.mounted) return;
                    _showAudioStorageDialog(context, ref, mb);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (isAdmin) ...[
            _buildSectionHeader('استوديو التسميع والتصحيح بالتجويد (AI)'),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.vpn_key_outlined,
                      color: settings.hasGeminiKey ? Colors.green : AppColors.gold,
                    ),
                    title: const Text('مفتاح التحليل الصوتي (Gemini API)', style: TextStyle(fontFamily: 'Cairo')),
                    subtitle: Text(
                      settings.hasGeminiKey
                          ? 'مُفعّل وجاهز للتصحيح المباشر بالصوت والتجويد'
                          : 'التدقيق التلقائي المدمج مفعّل بدون مفتاح • يمكنك إضافة مفتاح اختيارياً للتدقيق الصوتي المتقدم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: settings.hasGeminiKey ? Colors.green : AppColors.gold,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                    onTap: () => _showGeminiKeyDialog(context, ref),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.school_outlined, color: AppColors.gold),
                    title: const Text('مستوى دقة التصحيح', style: TextStyle(fontFamily: 'Cairo')),
                    trailing: DropdownButton<EvaluationStrictness>(
                      value: settings.evalStrictness,
                      underline: const SizedBox(),
                      items: EvaluationStrictness.values.map((level) {
                        return DropdownMenuItem(
                          value: level,
                          child: Text(
                            level.title,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) settingsNotifier.setEvalStrictness(val);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome, color: AppColors.gold),
                    title: const Text('نموذج التحليل الصوتي', style: TextStyle(fontFamily: 'Cairo')),
                    trailing: DropdownButton<String>(
                      value: GeminiRecitationService.availableModels.contains(settings.geminiModel)
                          ? settings.geminiModel
                          : GeminiRecitationService.availableModels.first,
                      underline: const SizedBox(),
                      items: GeminiRecitationService.availableModels.map((m) {
                        return DropdownMenuItem(
                          value: m,
                          child: Text(m, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) settingsNotifier.setGeminiModel(val);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                    title: const Text(
                      'تسجيل خروج الأدمن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                      ),
                    ),
                    subtitle: const Text(
                      'إخفاء إعدادات الذكاء الاصطناعي والعودة لوضع المستخدم العادي',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                    ),
                    onTap: () async {
                      await ref.read(adminAuthProvider.notifier).logoutAdmin();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم تسجيل خروج الأدمن')),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          _buildSectionHeader('التنبيهات والورد اليومي'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('تذكير الورد اليومي', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text('إشعار محلي يومياً في الموعد المحدد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  value: settings.dailyReminderEnabled,
                  onChanged: (val) async {
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await settingsNotifier.setDailyReminderEnabled(val);
                    if (!ok && context.mounted) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('يرجى السماح بصلاحية الإشعارات لتفعيل تذكير الورد اليومي.'),
                        ),
                      );
                    }
                  },
                ),
                if (settings.dailyReminderEnabled) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.alarm),
                    title: const Text('موعد التنبيه', style: TextStyle(fontFamily: 'Cairo')),
                    trailing: Chip(
                      label: Text(
                        '${settings.reminderTime.hour.toString().padLeft(2, '0')}:${settings.reminderTime.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                      ),
                    ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: settings.reminderTime,
                      );
                      if (picked != null) {
                        settingsNotifier.setReminderTime(picked);
                      }
                    },
                  ),
                ],
                if (JannahOverlayService.isSupported) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.bubble_chart_rounded, color: AppColors.gold),
                    title: const Text(
                      'الأيقونة العائمة للتسبيح السريع',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                    subtitle: const Text(
                      'إظهار فقاعة «ابني جنتك» فوق التطبيقات الأخرى للتسبيح السريع',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                    ),
                    value: ref.watch(jannahOverlayEnabledProvider),
                    onChanged: (val) async {
                      await ref
                          .read(jannahOverlayEnabledProvider.notifier)
                          .setEnabled(context, val);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          _buildSectionHeader('التقويم الهجري والأشهر الحرم'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                Builder(
                  builder: (context) {
                    final now = DateTime.now();
                    final hijriToday = HijriCalendarService.fromGregorian(
                      now,
                      dayOffset: settings.hijriDayOffset,
                    );
                    final nextRajab = HijriCalendarService.upcomingRajabDates(
                      now,
                      count: 1,
                      dayOffset: settings.hijriDayOffset,
                    ).first;
                    final nextRajabStr =
                        '${nextRajab.year}/${nextRajab.month.toString().padLeft(2, '0')}/${nextRajab.day.toString().padLeft(2, '0')}';

                    return Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.nights_stay_outlined, color: AppColors.gold),
                          title: const Text(
                            'تعديل التاريخ الهجري (أم القرى)',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                          subtitle: Text(
                            'التاريخ الحالي: ${hijriToday.formattedAr}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [-2, -1, 0, 1, 2].map((offset) {
                              final selected = settings.hijriDayOffset == offset;
                              final label = offset == 0
                                  ? 'تلقائي (0)'
                                  : (offset > 0 ? '+$offset يوم' : '$offset يوم');
                              return ChoiceChip(
                                label: Text(
                                  label,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                                selected: selected,
                                onSelected: (_) => settingsNotifier.setHijriDayOffset(offset),
                              );
                            }).toList(),
                          ),
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          secondary: const Icon(Icons.mosque_outlined, color: AppColors.gold),
                          title: const Text(
                            'تنبيه دخول شهر رجب (الأشهر الحرم)',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                          subtitle: Text(
                            'إشعار تلقائي في 1 رجب من كل عام هجري (الموعد القادم: $nextRajabStr)',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                          ),
                          value: settings.rajabNotificationEnabled,
                          onChanged: (val) async {
                            final messenger = ScaffoldMessenger.of(context);
                            final ok = await settingsNotifier.setRajabNotificationEnabled(val);
                            if (!context.mounted) return;
                            if (!ok) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى السماح بصلاحية الإشعارات لتفعيل تنبيه شهر رجب.',
                                  ),
                                ),
                              );
                            } else if (val) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تمت جدولة إشعار دخول شهر رجب (الموعد القادم: $nextRajabStr).',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.notifications_active_rounded,
                            color: AppColors.adaptiveHeading(isDark),
                          ),
                          title: const Text(
                            'تجربة إشعار شهر رجب',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                          subtitle: const Text(
                            'إرسال إشعار تجريبي فوري للتأكد من عمل التنبيهات',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                          ),
                          trailing: OutlinedButton(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final ok = await NotificationService.showRajabTestNotification();
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'تم إرسال إشعار تجريبي لشهر رجب المبارك.'
                                        : 'يرجى السماح بصلاحية الإشعارات أولاً.',
                                  ),
                                ),
                              );
                            },
                            child: const Text(
                              'تجربة',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _buildSectionHeader('إدارة البيانات والخصوصية'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: AppColors.adaptiveHeading(isDark)),
                  title: const Text('سياسة الخصوصية', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text('بياناتك وسجل حفظك محفوظ محلياً على جهازك', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => _showPrivacyDialog(context, isDark),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever, color: Colors.red),
                  title: const Text('مسح البيانات والتقدم', style: TextStyle(fontFamily: 'Cairo', color: Colors.red)),
                  subtitle: const Text('إعادة ضبط سجل الحفظ والإشارات المرجعية والكاش', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () => _showClearDataConfirmation(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _buildSectionHeader('المصادر والأمانة العلمية'),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.verified_user_outlined, color: AppColors.adaptiveHeading(isDark)),
                  title: const Text('توثيق النص القرآني', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  subtitle: const Text(
                    'نص المصحف الشريف العثماني مطابق لمصحف المدينة النبوية الصادر عن مجمع الملك فهد لطباعة المصحف الشريف، مع ترميز أحكام التجويد الكامل لجميع السور.',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.record_voice_over_outlined, color: AppColors.gold),
                  title: Text('توثيق الصوتيات والتلاوات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'التلاوات الصوتية مستضافة من مشروع EveryAyah.com المفتوح والمرخص للأغراض الإسلامية غير الربحية لـ 17 قارئاً معتمداً.',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.font_download_outlined),
                  title: Text('حقوق الخطوط العربية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'خط الأميري القرآني (Amiri Quran - د. خالد حسني - رخصة الخطوط المفتوحة OFL) وخط القاهرة (Cairo - محمد جابر - Google Fonts).',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.system_update_outlined,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                  title: const Text(
                    'التحقق من التحديثات',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'البحث عن أحدث إصدار وتثبيته مباشرة من داخل التطبيق',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                  trailing: _isCheckingUpdates
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.accentGold,
                          ),
                        )
                      : const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: _isCheckingUpdates ? null : _handleCheckForUpdates,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('عن تطبيق «جَوِّدْ»', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text('تطبيق عربي إسلامي أصلي 100% بدون إعلانات', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                  trailing: FutureBuilder<String>(
                    future: _installedVersionFuture,
                    builder: (context, snapshot) {
                      final ver = snapshot.data ?? '1.0.0';
                      return Text(
                        'v$ver (Native)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: AppColors.adaptiveSecondaryText(isDark),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                  onTap: _handleVersionTap,
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
        ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: AppColors.gold,
        ),
      ),
    );
  }

  Future<void> _showGeminiKeyDialog(BuildContext context, WidgetRef ref) async {
    final existingKey = await GeminiRecitationService.getEffectiveApiKey();
    if (!context.mounted) return;
    final ctrl = TextEditingController(text: existingKey);
    bool isValidating = false;
    String? validationFeedback;
    bool? validationSuccess;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.vpn_key, color: AppColors.gold),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'إعداد مفتاح Gemini API',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'يُستخدم المفتاح لتشغيل التحليل الصوتي الحقيقي للتلاوة وأحكام التجويد كلمة بكلمة:\n'
                      '1. افتح aistudio.google.com/apikey\n'
                      '2. اضغط Create API Key مجاناً\n'
                      '3. الصق المفتاح هنا واضغط حفظ وتحقق',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ctrl,
                      decoration: InputDecoration(
                        hintText: 'AIzaSy...',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        suffixIcon: ctrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setModalState(() => ctrl.clear()),
                              )
                            : null,
                      ),
                    ),
                    if (validationFeedback != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (validationSuccess == true ? Colors.green : Colors.red).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (validationSuccess == true ? Colors.green : Colors.red).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          validationFeedback!,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: validationSuccess == true ? Colors.green : Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (existingKey.isNotEmpty)
                  TextButton(
                    onPressed: isValidating
                        ? null
                        : () async {
                            await GeminiRecitationService.clearApiKey();
                            await ref.read(settingsProvider.notifier).refreshGeminiKeyStatus();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: const Text('مسح المفتاح', style: TextStyle(fontFamily: 'Cairo', color: Colors.red)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.deepEmerald,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isValidating
                      ? null
                      : () async {
                          final key = ctrl.text.trim();
                          if (key.isEmpty) return;
                          setModalState(() {
                            isValidating = true;
                            validationFeedback = null;
                          });
                          final res = await ref.read(geminiRecitationServiceProvider).validateApiKey(key);
                          if (res.valid) {
                            await GeminiRecitationService.saveApiKey(key);
                            if (res.detectedModel != null) {
                              await ref.read(settingsProvider.notifier).setGeminiModel(res.detectedModel!);
                            }
                            await ref.read(settingsProvider.notifier).refreshGeminiKeyStatus();
                          }
                          if (context.mounted) {
                            setModalState(() {
                              isValidating = false;
                              validationSuccess = res.valid;
                              validationFeedback = res.message;
                            });
                          }
                        },
                  child: isValidating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('حفظ وتحقق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showReciterDialog(BuildContext context, WidgetRef ref) {
    final quranData = ref.read(quranDataProvider);
    final selectedId = ref.read(settingsProvider).selectedReciterId;
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, controller) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'اختر القارئ الافتراضي (${quranData.reciters.length} قارئاً)',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: controller,
                    itemCount: quranData.reciters.length,
                    itemBuilder: (context, index) {
                      final r = quranData.reciters[index];
                      final isSelected = r.id == selectedId;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isSelected ? AppColors.gold : Colors.grey.withValues(alpha: 0.2),
                          foregroundColor: isSelected ? AppColors.deepEmerald : (isDark ? Colors.white70 : Colors.black87),
                          child: Text('${index + 1}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        ),
                        title: Text(r.name, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        subtitle: Text('${r.riwayah} • ${r.style}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                        trailing: isSelected ? Icon(Icons.check, color: AppColors.adaptiveHeading(isDark)) : null,
                        onTap: () {
                          settingsNotifier.setReciterId(r.id);
                          ref.read(quranAudioProvider.notifier).setReciter(r);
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
    );
  }

  void _showAudioStorageDialog(BuildContext context, WidgetRef ref, double mb) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('إدارة الملفات الصوتية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: Text(
          'المساحة المستخدمة للصوتيات المحملة: ${mb.toStringAsFixed(1)} ميجابايت.\n\nهل ترغب في حذف جميع الملفات الصوتية لتوفير المساحة؟',
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(audioDownloadServiceProvider).clearAllAudio();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حذف جميع الملفات الصوتية بنجاح')),
                );
              }
            },
            child: const Text('حذف الملفات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog(BuildContext context, bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.security, color: AppColors.adaptiveHeading(isDark)),
            const SizedBox(width: 8),
            const Text('سياسة الخصوصية والأمان', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: const SingleChildScrollView(
          child: Text(
            'نحن في تطبيق «جَوِّدْ» نلتزم بأعلى معايير الخصوصية والأمانة الدينية والأخلاقية:\n\n'
            '1. التسميع والتحليل الصوتي: تُحفظ تسجيلاتك مؤقتاً للمراجعة والمقارنة، وعند طلب التحليل بالذكاء الاصطناعي يُرسل مقطع الآية المسجل إلى Google Gemini API باستخدام مفتاحك الخاص المحفوظ محلياً لتقييم التشكيل والتجويد فقط.\n\n'
            '2. عدم جمع البيانات الشخصية: لا يتطلب التطبيق إنشاء حساب، ولا يجمع أي معلومات شخصية أو بيانات موقع جغرافي، وسجل ختمتك وإشاراتك المرجعية محفوظة محلياً على جهازك.\n\n'
            '3. الصلاحيات: صلاحية الميكروفون تُستخدم فقط أثناء ضغطك على زر التسجيل في استوديو التسميع، وصلاحية الإشعارات تُستخدم محلياً لتذكيرك بوردك اليومي.\n\n'
            '4. مجاني وبدون إعلانات: التطبيق مخصص لوجه الله تعالى وخدمة لكتابه الكريم.',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.7),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.deepEmerald, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('موافق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showClearDataConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('تأكيد مسح البيانات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.red)),
        content: const Text(
          'سيؤدي هذا الإجراء إلى مسح سجل التسميع، والإشارات المرجعية، وتقدم الختمة، والكاش المحلي.\n\nهل أنت متأكد من المتابعة؟',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(userProgressProvider.notifier).clearAllData();
              await ref.read(audioDownloadServiceProvider).clearAllAudio();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تمت إعادة ضبط جميع البيانات بنجاح')),
                );
              }
            },
            child: const Text('نعم، امسح كل البيانات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildQcfOfflineFontsTile(BuildContext context, WidgetRef ref) {
    final qcfState = ref.watch(qcfFontsDownloadProvider);
    final notifier = ref.read(qcfFontsDownloadProvider.notifier);

    return ListTile(
      leading: Icon(
        qcfState.isComplete ? Icons.verified_rounded : Icons.font_download_outlined,
        color: qcfState.isComplete ? Colors.green : AppColors.gold,
      ),
      title: const Text(
        'تحميل جميع خطوط المصحف (أوفلاين)',
        style: TextStyle(fontFamily: 'Cairo'),
      ),
      subtitle: qcfState.isDownloading
          ? Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'جاري تحميل خطوط QCF V4: ${qcfState.cachedCount} من ${qcfState.totalPages} صفحة (${(qcfState.progress * 100).round()}%)',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                  ),
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                    value: qcfState.progress,
                    color: AppColors.gold,
                    backgroundColor: AppColors.gold.withValues(alpha: 0.2),
                  ),
                ],
              ),
            )
          : Text(
              qcfState.error != null
                  ? qcfState.error!
                  : qcfState.isComplete
                      ? 'جميع الصفحات (${qcfState.totalPages}) جاهزة أوفلاين بالخط العثماني الملون QCF V4'
                      : 'خطوط QCF V4 (${qcfState.cachedCount} من ${qcfState.totalPages} محمّلة) — يحافظ على خفة التطبيق',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                color: qcfState.error != null ? Colors.redAccent : null,
              ),
            ),
      trailing: qcfState.isDownloading
          ? IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'إيقاف التحميل',
              onPressed: notifier.cancelDownload,
            )
          : qcfState.isComplete
              ? IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  tooltip: 'حذف الخطوط المخزنة',
                  onPressed: () => _confirmClearQcfFonts(context, ref),
                )
              : IconButton(
                  icon: const Icon(Icons.cloud_download_outlined, color: AppColors.gold),
                  tooltip: 'تحميل الكل',
                  onPressed: notifier.downloadAllFonts,
                ),
      onTap: qcfState.isDownloading
          ? null
          : qcfState.isComplete
              ? () => _confirmClearQcfFonts(context, ref)
              : notifier.downloadAllFonts,
    );
  }

  void _confirmClearQcfFonts(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'حذف خطوط المصحف المخزنة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'سيتم حذف ملفات خطوط QCF V4 المحمّلة مؤقتاً من مساحة الجهاز، وسيعتمد المصحف على الخط العثماني المدمج حتى تعيد تحميلها.',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(qcfFontsDownloadProvider.notifier).clearDownloadedFonts();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم حذف خطوط المصحف المخزنة', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                );
              }
            },
            child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
