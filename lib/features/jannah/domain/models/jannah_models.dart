import 'package:flutter/material.dart';

enum JannahPeriodFilter {
  today,
  all,
}

enum JannahCategory {
  treasure,
  palm,
  tree,
  house,
  palace,
  goodDeeds,
}

extension JannahCategoryInfo on JannahCategory {
  String get label => switch (this) {
        JannahCategory.treasure => 'كنز',
        JannahCategory.palm => 'نخيل',
        JannahCategory.tree => 'شجر',
        JannahCategory.house => 'بيت',
        JannahCategory.palace => 'قصر',
        JannahCategory.goodDeeds => 'حسنات',
      };

  IconData get icon => switch (this) {
        JannahCategory.treasure => Icons.star_rounded,
        JannahCategory.palm => Icons.spa_rounded,
        JannahCategory.tree => Icons.park_rounded,
        JannahCategory.house => Icons.house_rounded,
        JannahCategory.palace => Icons.mosque_rounded,
        JannahCategory.goodDeeds => Icons.check_circle_rounded,
      };

  Color get accentColor => switch (this) {
        JannahCategory.treasure => const Color(0xFFD4AF37),
        JannahCategory.palm => const Color(0xFF1F7A5C),
        JannahCategory.tree => const Color(0xFF2E7D32),
        JannahCategory.house => const Color(0xFFB88E28),
        JannahCategory.palace => const Color(0xFF145A43),
        JannahCategory.goodDeeds => const Color(0xFF00897B),
      };
}

class JannahDeedItem {
  final String id;
  final String title;
  final String dhikrText;
  final String rewardNote;
  final JannahCategory category;

  const JannahDeedItem({
    required this.id,
    required this.title,
    required this.dhikrText,
    required this.rewardNote,
    required this.category,
  });
}

const List<JannahDeedItem> jannahDeedsCatalog = [
  JannahDeedItem(
    id: 'treasure_hawqala',
    title: 'كنز من كنوز الجنة',
    dhikrText: 'لا حول ولا قوة إلا بالله',
    rewardNote: '«ألا أدلك على كنز من كنوز الجنة؟ لا حول ولا قوة إلا بالله»',
    category: JannahCategory.treasure,
  ),
  JannahDeedItem(
    id: 'palm_tasbeeh',
    title: 'غرس نخلة في الجنة',
    dhikrText: 'سبحان الله العظيم وبحمده',
    rewardNote: '«من قال سبحان الله العظيم وبحمده غُرست له نخلة في الجنة»',
    category: JannahCategory.palm,
  ),
  JannahDeedItem(
    id: 'tree_ghiras',
    title: 'غراس الجنة',
    dhikrText: 'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر',
    rewardNote: '«إن الجنة طيبة التربة عذبة الماء، وإن غراسها سبحان الله والحمد لله...»',
    category: JannahCategory.tree,
  ),
  JannahDeedItem(
    id: 'palace_ikhlas',
    title: 'قصر في الجنة',
    dhikrText: 'قراءة سورة الإخلاص 10 مرات',
    rewardNote: '«من قرأ قل هو الله أحد حتى يختمها عشر مرات بنى الله له قصراً في الجنة»',
    category: JannahCategory.palace,
  ),
  JannahDeedItem(
    id: 'house_rawatib',
    title: 'بيت في الجنة',
    dhikrText: 'السنن الرواتب (12 ركعة في اليوم والليلة)',
    rewardNote: '«ما من عبد مسلم يصلي لله كل يوم ثنتي عشرة ركعة تطوعاً إلا بنى الله له بيتاً في الجنة»',
    category: JannahCategory.house,
  ),
  JannahDeedItem(
    id: 'deed_salawat',
    title: 'حسنات ورفعة درجات',
    dhikrText: 'اللهم صلِّ وسلِّم على نبينا محمد',
    rewardNote: '«من صلى عليّ صلاة واحدة صلى الله عليه عشر صلوات وحط عنه عشر خطيئات»',
    category: JannahCategory.goodDeeds,
  ),
  JannahDeedItem(
    id: 'deed_istighfar',
    title: 'مغفرة وزيادة في الحسنات',
    dhikrText: 'أستغفر الله العظيم الذي لا إله إلا هو الحي القيوم وأتوب إليه',
    rewardNote: 'الاستغفار يمحو الذنوب ويجلب البركة والسكينة',
    category: JannahCategory.goodDeeds,
  ),
  JannahDeedItem(
    id: 'tree_kalimatan',
    title: 'كلمتان ثقيلتان في الميزان',
    dhikrText: 'سبحان الله وبحمده، سبحان الله العظيم',
    rewardNote: '«كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن»',
    category: JannahCategory.goodDeeds,
  ),
];

class JannahState {
  final Map<JannahCategory, int> todayCounts;
  final Map<JannahCategory, int> totalCounts;
  final Map<String, int> todayDeedCounts;
  final Map<String, int> totalDeedCounts;
  final String activeDayKey;
  final JannahPeriodFilter filter;

  const JannahState({
    this.todayCounts = const {},
    this.totalCounts = const {},
    this.todayDeedCounts = const {},
    this.totalDeedCounts = const {},
    this.activeDayKey = '',
    this.filter = JannahPeriodFilter.today,
  });

  int get todayTotal =>
      todayCounts.values.fold(0, (sum, count) => sum + count);

  int get allTimeTotal =>
      totalCounts.values.fold(0, (sum, count) => sum + count);

  int countForCategory(JannahCategory category, {bool? todayOnly}) {
    final useToday = todayOnly ?? (filter == JannahPeriodFilter.today);
    return (useToday ? todayCounts[category] : totalCounts[category]) ?? 0;
  }

  int countForDeed(String deedId, {bool? todayOnly}) {
    final useToday = todayOnly ?? (filter == JannahPeriodFilter.today);
    return (useToday ? todayDeedCounts[deedId] : totalDeedCounts[deedId]) ?? 0;
  }

  JannahState copyWith({
    Map<JannahCategory, int>? todayCounts,
    Map<JannahCategory, int>? totalCounts,
    Map<String, int>? todayDeedCounts,
    Map<String, int>? totalDeedCounts,
    String? activeDayKey,
    JannahPeriodFilter? filter,
  }) {
    return JannahState(
      todayCounts: todayCounts ?? this.todayCounts,
      totalCounts: totalCounts ?? this.totalCounts,
      todayDeedCounts: todayDeedCounts ?? this.todayDeedCounts,
      totalDeedCounts: totalDeedCounts ?? this.totalDeedCounts,
      activeDayKey: activeDayKey ?? this.activeDayKey,
      filter: filter ?? this.filter,
    );
  }
}
