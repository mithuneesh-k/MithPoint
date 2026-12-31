import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../finance/presentation/cashew_finance_sheets.dart';
import '../../finance/presentation/piggy_bank_widget.dart';
import 'mason_jar_widget.dart';

/// Unified Shelf displaying active Commitment Jars and Savings Piggy Banks side by side.
class TrackerShelfWidget extends StatelessWidget {
  const TrackerShelfWidget({
    super.key,
    required this.db,
    this.onTapJar,
  });

  final AppDatabase db;
  final void Function(Goal jar)? onTapJar;

  Map<String, dynamic> _decodeCfg(String raw) {
    try {
      final m = jsonDecode(raw);
      return m is Map<String, dynamic> ? m : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<List<Goal>>(
      stream: db.select(db.goals).watch(),
      builder: (ctx, gSnap) {
        final jars = (gSnap.data ?? const <Goal>[]).where((g) {
          if (g.status == 'archived') return false;
          final cfg = _decodeCfg(g.sourceConfigJson);
          return g.questPillar.toLowerCase() == 'commitment' &&
              cfg['commitment_type'] == 'ongoing_jar';
        }).toList();

        return StreamBuilder<List<SavingsGoal>>(
          stream: db.select(db.savingsGoals).watch(),
          builder: (ctx, sSnap) {
            final piggies = sSnap.data ?? const <SavingsGoal>[];

            return MithGlossyCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trackers Shelf',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Commitment Jars & Savings Piggy Banks',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      Chip(
                        label: Text(
                          '${jars.length} Jars · ${piggies.length} Piggy Banks',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Row 1: Commitment Jars
                  Text(
                    'COMMITMENT JARS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB).withValues(alpha: 0.55),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(18)),
                      border: Border.all(
                        color: const Color(0xFFD97706).withValues(alpha: 0.22),
                      ),
                    ),
                    child: jars.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No ongoing Commitment Jars yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final jar in jars) ...[
                                  Builder(builder: (_) {
                                    final cfg = _decodeCfg(jar.sourceConfigJson);
                                    final style =
                                        cfg['jar_style'] == 'coins'
                                            ? 'coins'
                                            : 'liquid';
                                    final cur =
                                        (cfg['jar_current'] as num?)?.toInt() ??
                                            jar.currentValue;
                                    final cap =
                                        (cfg['jar_capacity'] as num?)?.toInt() ??
                                            (jar.targetValue > 0
                                                ? jar.targetValue
                                                : 5);
                                    final hex = cfg['jar_color']?.toString() ??
                                        (style == 'coins'
                                            ? '#F59E0B'
                                            : '#0D9488');
                                    final c =
                                        CategoryIcons.parseHex(hex, cs.primary);
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () => onTapJar?.call(jar),
                                      child: SizedBox(
                                        width: 102,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 4, vertical: 4),
                                          child: Column(
                                            children: [
                                              MasonJarVisual(
                                                current: cur,
                                                capacity: cap,
                                                style: style,
                                                color: c,
                                                width: 68,
                                                height: 86,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                jar.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                  ),
                  _woodenPlank(),
                  const SizedBox(height: 14),

                  // Row 2: Savings Piggy Banks
                  Text(
                    'SAVINGS PIGGY BANKS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF).withValues(alpha: 0.65),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(18)),
                      border: Border.all(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.22),
                      ),
                    ),
                    child: piggies.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No Piggy Banks yet. Add one from Finance.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final pg in piggies) ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      builder: (_) => const SizedBox(
                                        height: 560,
                                        child: PiggyBanksSheet(),
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: 112,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 4),
                                        child: Column(
                                          children: [
                                            PiggyBankGraphic(
                                              color: CategoryIcons.parseHex(
                                                  pg.colorHex, cs.primary),
                                              size: 'medium',
                                              progress: pg.targetAmountMinor <= 0
                                                  ? 0.0
                                                  : (pg.currentAmountMinor /
                                                          pg.targetAmountMinor)
                                                      .clamp(0.0, 1.0),
                                              isBroken: pg.isCompleted,
                                              label:
                                                  '${pg.targetAmountMinor <= 0 ? 0 : ((pg.currentAmountMinor / pg.targetAmountMinor).clamp(0.0, 1.0) * 100).round()}%',
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              pg.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                const Icon(LucideIcons.coins,
                                                    size: 10),
                                                const SizedBox(width: 3),
                                                Text(
                                                  '₹${(pg.currentAmountMinor / 100).toStringAsFixed(0)}/${(pg.targetAmountMinor / 100).toStringAsFixed(0)}',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: cs.onSurfaceVariant,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                  ),
                  _woodenPlank(),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _woodenPlank() {
    return Container(
      height: 11,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFD4A373), Color(0xFFBC8A5F), Color(0xFF9C6644)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF78461E).withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
    );
  }
}
