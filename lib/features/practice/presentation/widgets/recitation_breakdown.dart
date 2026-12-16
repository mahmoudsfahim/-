import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/models/evaluation_models.dart';

class RecitationBreakdown extends StatelessWidget {
  final RecitationEvaluationResult result;
  final bool isPlayingReference;
  final VoidCallback onReference;
  final VoidCallback? onNext;
  final VoidCallback onRetry;

  const RecitationBreakdown({
    super.key,
    required this.result,
    required this.isPlayingReference,
    required this.onReference,
    required this.onNext,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color statusColor;
    IconData statusIcon;
    String statusTitle;

    switch (result.status) {
      case RecitationStatus.matched:
        statusColor = isDark ? Colors.green[400]! : Colors.green[700]!;
        statusIcon = Icons.check_circle_rounded;
        statusTitle = 'تطابقت الكلمات مع الآية';
        break;
      case RecitationStatus.hasMistakes:
        statusColor = isDark ? Colors.orange[300]! : Colors.red[700]!;
        statusIcon = Icons.warning_amber_rounded;
        statusTitle = 'راجع الكلمات المميزة';
        break;
      case RecitationStatus.unclearAudio:
        statusColor = isDark ? Colors.amber[300]! : Colors.orange[800]!;
        statusIcon = Icons.hearing_disabled_rounded;
        statusTitle = 'لم يتم التعرف على التلاوة بوضوح';
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Honest Status Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: statusColor.withValues(alpha: 0.45),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Icon(statusIcon, color: statusColor, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: statusColor,
                      ),
                    ),
                    Text(
                      'المستوى: ${result.strictness.title}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.gold,
                      ),
                    ),
                    Text(
                      result.statusDescription.isNotEmpty
                          ? result.statusDescription
                          : 'النتيجة الإجمالية: ${result.totalScore}% (${result.correctWordsCount} من ${result.totalWordsCount} كلمة متقنة)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${result.totalScore}%',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (!result.hasAudioScores) ...[
          _buildScoreMiniCard(
            'مطابقة كلمات الآية',
            result.memorizationScore,
            const Color(0xFF1565C0),
            isDark,
          ),
          const SizedBox(height: 8),
          const Text(
            'التقييم المحلي يقارن النص المفرّغ بالآية. مواضع التجويد للتدريب فقط. لا يقيس التطبيق هنا المخارج أو أزمنة المدود والغنن.',
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: _buildScoreMiniCard(
                  'صحة الحفظ',
                  result.memorizationScore,
                  const Color(0xFF1565C0),
                  isDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildScoreMiniCard(
                  'التشكيل والنطق',
                  result.pronunciationScore!,
                  const Color(0xFF2E7D32),
                  isDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildScoreMiniCard(
                  'أحكام التجويد',
                  result.tajweedScore!,
                  AppColors.gold,
                  isDark,
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),

        // 3. Color-Coded Words Breakdown
        const Text(
          'تمييز الكلمات (اضغط على أي كلمة للتفاصيل والتصحيح):',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: result.words.map((word) {
            Color chipBg;
            switch (word.status) {
              case WordStatus.correct:
                chipBg = const Color(0xFF1E7E34);
                break;
              case WordStatus.substituted:
                chipBg = const Color(0xFFC82333);
                break;
              case WordStatus.missing:
                chipBg = const Color(0xFF5A6268);
                break;
              case WordStatus.needsAttention:
                chipBg = const Color(0xFFD97706);
                break;
              case WordStatus.extra:
                chipBg = const Color(0xFF6F42C1);
                break;
            }

            return InkWell(
              onTap: () => _showWordDetailSheet(context, word),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  word.textUthmani,
                  style: const TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 16,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),

        // 4. Discovered Mistakes & Tajweed Corrections
        if (result.mistakesList.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.highlight_off,
                      color: Colors.red,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'كلمات للمراجعة (${result.mistakesList.length}):',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Colors.red,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...result.mistakesList.map((m) {
                  final isTajweedAlert = m.status == WordStatus.needsAttention;
                  final accentCol = isTajweedAlert
                      ? Colors.orange[700]!
                      : Colors.red;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF221A1A) : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accentCol.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'الكلمة: ﴿ ${m.textUthmani} ﴾',
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.adaptiveHeading(isDark),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accentCol.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                m.ruleTitle ??
                                    (m.status == WordStatus.missing
                                        ? 'كلمة متروكة'
                                        : (isTajweedAlert
                                              ? (result.hasAudioScores ? 'تنبيه تجويدي' : 'راجع التشكيل')
                                              : 'اختلاف في النص أو التشكيل')),
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10.5,
                                  color: accentCol,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (m.spokenText != null &&
                            m.spokenText!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'ما سُمع في التلاوة: "${m.spokenText}"',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: accentCol,
                            ),
                          ),
                        ],
                        if (m.correction != null &&
                            m.correction!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'النص المطلوب: ${m.correction}',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                        if (m.advice != null && m.advice!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'التوجيه العملي: ${m.advice}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 5. General Tajweed Notes from Evaluator
        if (result.tajweedNotes.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'توصيات التجويد والأداء:',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ),
                const SizedBox(height: 6),
                ...result.tajweedNotes.map(
                  (note) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '• ',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            note,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: AppColors.adaptivePrimaryText(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 6. General Feedback
        if (result.summaryFeedback != null &&
            result.summaryFeedback!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              result.summaryFeedback!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 7. Correction Listening + Next Ayah + Re-evaluate
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: isPlayingReference
                ? AppColors.gold
                : AppColors.gold.withValues(alpha: 0.16),
            foregroundColor: isPlayingReference
                ? AppColors.deepEmerald
                : AppColors.adaptiveHeading(isDark),
            elevation: 0,
            side: const BorderSide(color: AppColors.gold, width: 1.3),
            padding: const EdgeInsets.symmetric(vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: Icon(
            isPlayingReference
                ? Icons.stop_circle_outlined
                : Icons.volume_up_rounded,
            size: 20,
          ),
          label: Text(
            isPlayingReference
                ? 'إيقاف تلاوة الشيخ'
                : 'استمع لتلاوة الشيخ الصحيحة لتصحيح هذه الآية',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
            ),
          ),
          onPressed: onReference,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepEmerald,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text(
                  'الانتقال للآية التالية للتسميع',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: onNext,
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              tooltip: 'إعادة التسميع',
              icon: const Icon(Icons.refresh, color: AppColors.gold),
              onPressed: onRetry,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScoreMiniCard(
    String label,
    int score,
    Color color,
    bool isDark,
  ) {
    final displayCol = isDark && color.computeLuminance() < 0.2
        ? AppColors.goldLight
        : color;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: displayCol.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: displayCol.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            '$score%',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: displayCol,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10.5,
              color: AppColors.adaptiveSecondaryText(isDark),
            ),
          ),
        ],
      ),
    );
  }

  void _showWordDetailSheet(BuildContext context, EvaluatedWord word) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String statusText;
        switch (word.status) {
          case WordStatus.correct:
            statusText = 'الكلمة مطابقة للنص';
            break;
          case WordStatus.substituted:
            statusText = 'اختلاف في الكلمة أو التشكيل';
            break;
          case WordStatus.missing:
            statusText = 'كلمة ناقصة أو متروكة';
            break;
          case WordStatus.needsAttention:
            statusText = result.hasAudioScores
                ? 'ملاحظة تجويدية'
                : 'راجع التشكيل';
            break;
          case WordStatus.extra:
            statusText = 'كلمة زائدة';
            break;
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'الكلمة: ${word.textUthmani}',
                  style: const TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'الحالة: $statusText',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (word.ruleCategory != null &&
                    word.ruleCategory!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'المجال: ${word.ruleCategory}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.gold,
                    ),
                  ),
                ],
                if (word.spokenText != null && word.spokenText!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'ما تم رصده: "${word.spokenText}"',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: Colors.red,
                    ),
                  ),
                ],
                if (word.correction != null && word.correction!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'الصواب والتشكيل المطلوب: ${word.correction}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
                if (word.ruleTitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'الحكم: ${word.ruleTitle}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: AppColors.gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
                if (word.advice != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'التوجيه: ${word.advice}',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}
