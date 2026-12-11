import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Örnek (demo) verilerle çalışan ekranların başında gösterilen açık etiket.
class SampleDataBanner extends StatelessWidget {
  final bool isTr;
  final String? trText;
  final String? enText;

  const SampleDataBanner({
    super.key,
    required this.isTr,
    this.trText,
    this.enText,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BecomePalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ZirvColors.gold.withValues(alpha: palette.isDark ? 0.12 : 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ZirvColors.gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: ZirvColors.gold,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isTr ? 'ÖRNEK' : 'SAMPLE',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: ZirvColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isTr
                  ? (trText ??
                      'Bu ekrandaki kullanıcılar ve veriler örnektir. Gerçek topluluk yakında.')
                  : (enText ??
                      'Users and data on this screen are samples. The real community is coming soon.'),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
