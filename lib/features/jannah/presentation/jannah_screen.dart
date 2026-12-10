import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/vibrant_buttons.dart';
import '../data/jannah_overlay_service.dart';
import '../data/jannah_service.dart';
import '../domain/models/jannah_models.dart';

/// Interactive 'ابني جنتك' (Build Your Jannah) screen allowing users to record
/// daily dhikr and good deeds, track 6 plantation categories ('غرسك'), and
/// inspect daily vs all-time persisted progress.
class JannahScreen extends ConsumerStatefulWidget {
  const JannahScreen({super.key});

  @override
  ConsumerState<JannahScreen> createState() => _JannahScreenState();
}

class _JannahScreenState extends ConsumerState<JannahScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(jannahProvider.notifier).reloadFromStorage();
      ref.read(jannahOverlayEnabledProvider.notifier).syncFromNative();
      ref.read(jannahOverlaySizeProvider.notifier).loadSavedSize();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(jannahProvider.notifier).reloadFromStorage();
      ref.read(jannahOverlayEnabledProvider.notifier).syncFromNative();
      ref.read(jannahOverlaySizeProvider.notifier).loadSavedSize();
    }
  }
  String? _lastCelebratedDeedId;
  JannahCategory? _lastCelebratedCategory;
  int _celebrationEpoch = 0;

  JannahDeedItem _primaryDeedForCategory(JannahCategory category) {
    return jannahDeedsCatalog.firstWhere(
      (d) => d.category == category,
      orElse: () => jannahDeedsCatalog.first,
    );
  }

  void _onDeedTapped(JannahDeedItem deed) {
    final nextTodayTotal = ref.read(jannahProvider).todayTotal + 1;
    final isMilestone = nextTodayTotal % 33 == 0 || nextTodayTotal % 10 == 0;
    if (isMilestone) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _lastCelebratedDeedId = deed.id;
      _lastCelebratedCategory = deed.category;
      _celebrationEpoch++;
    });
    ref.read(jannahProvider.notifier).recordDeed(deed);

    if (isMilestone && mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF104735),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.gold, width: 1),
          ),
          content: Text(
            'ما شاء الله! أتممت $nextTodayTotal تسبيحة اليوم • غرست  في الجنة 🌴',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
      );
    }
  }

  void _showCategoryQuickSheet(JannahCategory category) {
    HapticFeedback.mediumImpact();
    final deed = _primaryDeedForCategory(category);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final jannahState = sheetRef.watch(jannahProvider);
          final todayCount = jannahState.countForCategory(category, todayOnly: true);
          final totalCount = jannahState.countForCategory(category, todayOnly: false);

          return SafeArea(
            top: false,
            child: Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF13221B) : const Color(0xFFFFFDF7),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: const Border(
                  top: BorderSide(color: AppColors.gold, width: 1.6),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 24,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: category.accentColor.withValues(alpha: 0.16),
                        child: Icon(category.icon, color: category.accentColor),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              deed.title,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.adaptiveHeading(isDark),
                              ),
                            ),
                            Text(
                              'اليوم: $todayCount • الإجمالي: $totalCount',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                color: AppColors.adaptiveSecondaryText(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: isDark ? 0.12 : 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          deed.dhikrText,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.adaptivePrimaryText(isDark),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          deed.rewardNote,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: AppColors.adaptiveSecondaryText(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF104735),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => _onDeedTapped(deed),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      label: Text(
                        'سبّح (+1 )',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final jannah = ref.watch(jannahProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showToday = jannah.filter == JannahPeriodFilter.today;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hPad = ResponsiveContainer.adaptiveHorizontalPadding(screenWidth);
    final isTwoColDeeds = ResponsiveContainer.isTwoColumnWidth(screenWidth);
    final isSingleRowGhars = screenWidth >= ResponsiveBreakpoints.wideGrid;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          leading: const Center(child: BrandEmblemButton(size: 32)),
          title: const Text('ابني جنتك'),
          actions: [
            IconButton(
              tooltip: 'رجوع',
              icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
              onPressed: () => Navigator.maybePop(context),
            ),
          ],
        ),
        body: ResponsiveContainer(
          maxWidth: 840,
          applyAdaptiveHorizontalPadding: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 32),
            children: [
              _buildTopSummaryCard(jannah, showToday, isDark),
              if (JannahOverlayService.isSupported) ...[
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    final overlayOn = ref.watch(jannahOverlayEnabledProvider);
                    final circleSizeDp = ref.watch(jannahOverlaySizeProvider);
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: overlayOn
                            ? (isDark ? const Color(0xFF153629) : const Color(0xFFEDF7F2))
                            : (isDark ? const Color(0xFF1A2923) : Colors.white),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: overlayOn ? AppColors.gold : AppColors.gold.withValues(alpha: 0.35),
                          width: overlayOn ? 1.6 : 1.0,
                        ),
                        boxShadow: overlayOn
                            ? [BoxShadow(color: AppColors.gold.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 2))]
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SwitchListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            secondary: Icon(
                              Icons.bubble_chart_rounded,
                              color: overlayOn ? AppColors.gold : AppColors.adaptiveSecondaryText(isDark),
                            ),
                            title: const Text(
                              'الأيقونة العائمة للتسبيح السريع',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              overlayOn
                                  ? 'مفعّلة الآن • يمكنك تغيير حجم الدائرة من أزرار + / − أو بالقرص بإصبعين'
                                  : 'إظهار فقاعة تسبيح عائمة فوق التطبيقات الأخرى (اختياري)',
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                            ),
                            value: overlayOn,
                            activeThumbColor: AppColors.gold,
                            onChanged: (val) async {
                              HapticFeedback.selectionClick();
                              await ref.read(jannahOverlayEnabledProvider.notifier).setEnabled(context, val);
                            },
                          ),
                          if (overlayOn)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: _OverlaySizePresetRow(
                                currentSizeDp: circleSizeDp,
                                isDark: isDark,
                                onSelectSize: (sizeDp) {
                                  HapticFeedback.selectionClick();
                                  ref.read(jannahOverlaySizeProvider.notifier).setSizeDp(sizeDp);
                                },
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 18),

              // Section Title: غرسك
              _buildSectionTitleRow(
                icon: Icons.auto_awesome_rounded,
                title: 'غرسك',
                subtitle: showToday ? 'إحصائيات اليوم' : 'الإجمالي التراكمي',
                isDark: isDark,
              ),
              const SizedBox(height: 10),
              _buildGharsGrid(jannah, showToday, isDark, singleRow: isSingleRowGhars),
              const SizedBox(height: 22),

              // Section Title: أعمال الغرس
              _buildSectionTitleRow(
                icon: Icons.spa_rounded,
                title: 'أعمال الغرس',
                subtitle: 'اضغط للذكر والاحتساب',
                isDark: isDark,
              ),
              const SizedBox(height: 10),
              if (isTwoColDeeds)
                for (int i = 0; i < jannahDeedsCatalog.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _buildDeedCard(
                              deed: jannahDeedsCatalog[i],
                              count: jannah.countForDeed(jannahDeedsCatalog[i].id, todayOnly: showToday),
                              isCelebrating: _lastCelebratedDeedId == jannahDeedsCatalog[i].id,
                              celebrationEpoch: _celebrationEpoch,
                              isDark: isDark,
                              bottomPadding: 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: i + 1 < jannahDeedsCatalog.length
                                ? _buildDeedCard(
                                    deed: jannahDeedsCatalog[i + 1],
                                    count: jannah.countForDeed(jannahDeedsCatalog[i + 1].id, todayOnly: showToday),
                                    isCelebrating: _lastCelebratedDeedId == jannahDeedsCatalog[i + 1].id,
                                    celebrationEpoch: _celebrationEpoch,
                                    isDark: isDark,
                                    bottomPadding: 0,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  )
              else
                ...jannahDeedsCatalog.map(
                  (deed) => _buildDeedCard(
                    deed: deed,
                    count: jannah.countForDeed(deed.id, todayOnly: showToday),
                    isCelebrating: _lastCelebratedDeedId == deed.id,
                    celebrationEpoch: _celebrationEpoch,
                    isDark: isDark,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.vibrantGoldStart),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppColors.adaptiveHeading(isDark),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.adaptiveSecondaryText(isDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopSummaryCard(JannahState jannah, bool showToday, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF1A3A2E), Color(0xFF0E221A)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              )
            : AppColors.vibrantEmeraldGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.vibrantGoldStart.withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: AppColors.emeraldGlowShadow(intensity: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: AppColors.vibrantGoldGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppColors.goldGlowShadow(intensity: 0.45),
                ),
                child: const Icon(
                  Icons.mosque_rounded,
                  color: AppColors.primaryDeepEmerald,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'حديقة الجنة وغراس الآخرة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '«أكثروا من غراس الجنة فإنه عذب ماؤها»',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.accentGoldLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SummaryStatPill(
                  label: 'اليوم',
                  count: jannah.todayTotal,
                  icon: Icons.wb_sunny_rounded,
                  highlighted: showToday,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(jannahProvider.notifier).setFilter(JannahPeriodFilter.today);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStatPill(
                  label: 'الإجمالي',
                  count: jannah.allTimeTotal,
                  icon: Icons.all_inclusive_rounded,
                  highlighted: !showToday,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(jannahProvider.notifier).setFilter(JannahPeriodFilter.all);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: AppColors.vibrantGoldStart.withValues(alpha: 0.30),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _PeriodToggleSegment(
                    label: 'اليوم',
                    isSelected: showToday,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(jannahProvider.notifier).setFilter(JannahPeriodFilter.today);
                    },
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _PeriodToggleSegment(
                    label: 'الكل',
                    isSelected: !showToday,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(jannahProvider.notifier).setFilter(JannahPeriodFilter.all);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGharsGrid(
    JannahState jannah,
    bool showToday,
    bool isDark, {
    bool singleRow = false,
  }) {
    const allCategories = [
      JannahCategory.treasure,
      JannahCategory.palm,
      JannahCategory.tree,
      JannahCategory.house,
      JannahCategory.palace,
      JannahCategory.goodDeeds,
    ];

    Widget buildRow(List<JannahCategory> categories) {
      return Row(
        children: [
          for (int i = 0; i < categories.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _GharsCategoryCard(
                category: categories[i],
                count: jannah.countForCategory(categories[i], todayOnly: showToday),
                isDark: isDark,
                isCelebrating: _lastCelebratedCategory == categories[i],
                celebrationEpoch: _celebrationEpoch,
                onTap: () => _onDeedTapped(_primaryDeedForCategory(categories[i])),
                onLongPress: () => _showCategoryQuickSheet(categories[i]),
              ),
            ),
          ],
        ],
      );
    }

    if (singleRow) {
      return buildRow(allCategories);
    }

    return Column(
      children: [
        buildRow(allCategories.sublist(0, 3)),
        const SizedBox(height: 8),
        buildRow(allCategories.sublist(3, 6)),
      ],
    );
  }

  Widget _buildDeedCard({
    required JannahDeedItem deed,
    required int count,
    required bool isCelebrating,
    required int celebrationEpoch,
    required bool isDark,
    double bottomPadding = 10,
  }) {
    final category = deed.category;
    final cardBg = isDark ? const Color(0xFF1A2923) : Colors.white;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: TactilePressWrapper(
        pressedScale: 0.96,
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: category.accentColor.withValues(alpha: isDark ? 0.48 : 0.34),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: category.accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                color: cardBg,
                borderRadius: BorderRadius.circular(15),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  splashColor: AppColors.vibrantEmeraldStart.withValues(alpha: 0.22),
                  highlightColor: AppColors.vibrantGoldStart.withValues(alpha: 0.14),
                  onTap: () => _onDeedTapped(deed),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                category.accentColor.withValues(alpha: 0.22),
                                category.accentColor.withValues(alpha: 0.08),
                              ],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: category.accentColor.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Icon(
                            category.icon,
                            color: isDark ? AppColors.accentGoldLight : category.accentColor,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      deed.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.adaptiveHeading(isDark),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.vibrantGoldStart.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '+1 ${category.label}',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.vibrantGoldEnd,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                deed.dhikrText,
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.adaptivePrimaryText(isDark),
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                deed.rewardNote,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10.5,
                                  color: AppColors.adaptiveSecondaryText(isDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Semantics(
                          button: true,
                          label: 'تسبيح ${deed.title} - العداد $count',
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('pill_bounce_${deed.id}_${isCelebrating ? celebrationEpoch : 0}'),
                            tween: Tween(
                              begin: isCelebrating ? 1.18 : 1.0,
                              end: 1.0,
                            ),
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.elasticOut,
                            builder: (context, scale, child) => Transform.scale(
                              scale: scale,
                              child: child,
                            ),
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 54),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                gradient: AppColors.vibrantEmeraldGradient,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.vibrantGoldStart,
                                  width: 1.4,
                                ),
                                boxShadow: AppColors.emeraldGlowShadow(intensity: 0.75),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    transitionBuilder: (child, anim) => ScaleTransition(
                                      scale: anim,
                                      child: child,
                                    ),
                                    child: Text(
                                      '$count',
                                      key: ValueKey('deed_count_${deed.id}_$count'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.accentGoldLight,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_circle_outline_rounded,
                                        size: 10,
                                        color: AppColors.accentGoldLight,
                                      ),
                                      SizedBox(width: 2),
                                      Text(
                                        'تسبيح',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white70,
                                          height: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (isCelebrating)
              Positioned(
                left: 10,
                top: -12,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('burst_${deed.id}_$celebrationEpoch'),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 480),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, child) {
                      return Opacity(
                        opacity: (1.0 - progress).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, -14 * progress),
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: AppColors.vibrantGoldGradient,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: AppColors.goldGlowShadow(intensity: 0.5),
                      ),
                      child: Text(
                        '+1 ${category.label} ✨',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDeepEmerald,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStatPill extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  final bool highlighted;
  final VoidCallback onTap;

  const _SummaryStatPill({
    required this.label,
    required this.count,
    required this.icon,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: highlighted
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.black.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highlighted
                  ? AppColors.vibrantGoldStart
                  : Colors.white.withValues(alpha: 0.16),
              width: highlighted ? 1.5 : 0.8,
            ),
          ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: highlighted ? AppColors.accentGoldLight : Colors.white70,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: Colors.white70,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: child,
                  ),
                  child: Text(
                    '$count',
                    key: ValueKey('stat_${label}_$count'),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentGoldLight,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }
}

class _PeriodToggleSegment extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _PeriodToggleSegment({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            gradient: isSelected ? AppColors.vibrantGoldGradient : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: isSelected ? AppColors.primaryDeepEmerald : Colors.white70,
            ),
          ),
        ),
      ),
    );
  }
}

class _GharsCategoryCard extends StatelessWidget {
  final JannahCategory category;
  final int count;
  final bool isDark;
  final bool isCelebrating;
  final int celebrationEpoch;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _GharsCategoryCard({
    required this.category,
    required this.count,
    required this.isDark,
    required this.isCelebrating,
    required this.celebrationEpoch,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return TactilePressWrapper(
      pressedScale: 0.94,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(15),
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: onTap,
              onLongPress: onLongPress,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF1D2E27), const Color(0xFF14211C)]
                        : [Colors.white, AppColors.surfaceWarmLight],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isCelebrating
                        ? AppColors.vibrantGoldStart
                        : category.accentColor.withValues(alpha: isDark ? 0.42 : 0.34),
                    width: isCelebrating ? 1.7 : 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isCelebrating ? AppColors.gold : category.accentColor)
                          .withValues(alpha: isCelebrating ? 0.28 : (isDark ? 0.12 : 0.08)),
                      blurRadius: isCelebrating ? 12 : 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: category.accentColor.withValues(alpha: 0.15),
                        border: Border.all(color: category.accentColor.withValues(alpha: 0.45)),
                      ),
                      child: Icon(
                        category.icon,
                        size: 20,
                        color: isDark ? AppColors.accentGoldLight : category.accentColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(scale: anim, child: child),
                      ),
                      child: Text(
                        '$count',
                        key: ValueKey('cat_${category.name}_$count'),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.adaptiveHeading(isDark),
                          height: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        category.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.adaptiveSecondaryText(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isCelebrating && celebrationEpoch > 0)
            Positioned(
              left: 0,
              right: 0,
              top: -10,
              child: IgnorePointer(
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('ghars_float_${category.name}_$celebrationEpoch'),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, child) {
                      return Opacity(
                        opacity: (1.0 - progress).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, -16 * progress),
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: AppColors.vibrantGoldGradient,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        '+1',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDeepEmerald,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OverlaySizePresetRow extends StatelessWidget {
  final int currentSizeDp;
  final bool isDark;
  final ValueChanged<int> onSelectSize;

  const _OverlaySizePresetRow({
    required this.currentSizeDp,
    required this.isDark,
    required this.onSelectSize,
  });

  static const _presets = [
    ('صغير', JannahOverlayService.smallPresetDp),
    ('متوسط', JannahOverlayService.mediumPresetDp),
    ('كبير', JannahOverlayService.largePresetDp),
  ];

  @override
  Widget build(BuildContext context) {
    final canShrink = currentSizeDp > JannahOverlayService.minCircleSizeDp;
    final canEnlarge = currentSizeDp < JannahOverlayService.maxCircleSizeDp;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.22)
            : AppColors.surfaceWarmLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.24 : 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.photo_size_select_small_rounded,
                size: 16,
                color: AppColors.adaptiveHeading(isDark),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'حجم الدائرة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptivePrimaryText(isDark),
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.remove_rounded,
                tooltip: 'تصغير الدائرة',
                enabled: canShrink,
                isDark: isDark,
                onTap: () => onSelectSize(currentSizeDp - 18),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '$currentSizeDp',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.adaptiveSecondaryText(isDark),
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.add_rounded,
                tooltip: 'تكبير الدائرة',
                enabled: canEnlarge,
                isDark: isDark,
                onTap: () => onSelectSize(currentSizeDp + 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in _presets)
                _SizeChip(
                  label: preset.$1,
                  selected: (currentSizeDp - preset.$2).abs() <= 6,
                  isDark: isDark,
                  onTap: () => onSelectSize(preset.$2),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SizeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _SizeChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.vibrantGoldGradient : null,
          color: selected
              ? null
              : (isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.white.withValues(alpha: 0.85)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? AppColors.accentGoldDark
                : AppColors.gold.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: selected
                ? AppColors.primaryDeepEmerald
                : AppColors.adaptivePrimaryText(isDark),
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final bool isDark;
  final VoidCallback onTap;

  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: enabled
                ? AppColors.deepEmerald.withValues(alpha: isDark ? 0.8 : 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled
                  ? AppColors.gold.withValues(alpha: 0.5)
                  : AppColors.adaptiveBorder(isDark),
            ),
          ),
          child: Icon(
            icon,
            size: 15,
            color: enabled
                ? AppColors.adaptiveHeading(isDark)
                : AppColors.adaptiveSecondaryText(isDark).withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}