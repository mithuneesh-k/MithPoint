import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

class MithPillarMeta {
  const MithPillarMeta({
    required this.name,
    required this.color,
    required this.ringColor,
    required this.description,
    required this.icon,
  });

  final String name;
  final Color color;
  final Color ringColor;
  final String description;
  final IconData icon;

  Color get dotColor => name == 'Life' ? const Color(0xFFFFFFFF) : color;

  Color badgeBg(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return name == 'Life'
          ? const Color(0xFF334155)
          : color.withValues(alpha: 0.22);
    }
    return switch (name) {
      'Body' => const Color(0xFFFEF9C3),
      'Mind' => const Color(0xFFDCFCE7),
      'Career' => const Color(0xFFDBEAFE),
      'Heart' => const Color(0xFFFEE2E2),
      _ => const Color(0xFFFFFFFF),
    };
  }

  Color badgeBorder(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return name == 'Life'
          ? const Color(0xFF94A3B8)
          : color.withValues(alpha: 0.65);
    }
    return switch (name) {
      'Body' => const Color(0xFFFDE047),
      'Mind' => const Color(0xFF86EFAC),
      'Career' => const Color(0xFF93C5FD),
      'Heart' => const Color(0xFFFCA5A5),
      _ => const Color(0xFFCBD5E1),
    };
  }

  Color badgeText(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return switch (name) {
        'Body' => const Color(0xFFFDE047),
        'Mind' => const Color(0xFF86EFAC),
        'Career' => const Color(0xFF93C5FD),
        'Heart' => const Color(0xFFFCA5A5),
        _ => const Color(0xFFF8FAFC),
      };
    }
    return switch (name) {
      'Body' => const Color(0xFF854D0E),
      'Mind' => const Color(0xFF166534),
      'Career' => const Color(0xFF1E40AF),
      'Heart' => const Color(0xFFB91C1C),
      _ => const Color(0xFF334155),
    };
  }
}

class MithPillars {
  static const List<MithPillarMeta> all = [
    MithPillarMeta(
      name: 'Body',
      color: Color(0xFFEAB308),
      ringColor: Color(0xFFCA8A04),
      description: '',
      icon: LucideIcons.dumbbell,
    ),
    MithPillarMeta(
      name: 'Mind',
      color: Color(0xFF16A34A),
      ringColor: Color(0xFF15803D),
      description: '',
      icon: LucideIcons.leaf,
    ),
    MithPillarMeta(
      name: 'Career',
      color: Color(0xFF0866FF),
      ringColor: Color(0xFF1D4ED8),
      description: '',
      icon: LucideIcons.briefcase,
    ),
    MithPillarMeta(
      name: 'Heart',
      color: Color(0xFFEF4444),
      ringColor: Color(0xFFDC2626),
      description: '',
      icon: LucideIcons.heart,
    ),
    MithPillarMeta(
      name: 'Life',
      color: Color(0xFF64748B),
      ringColor: Color(0xFF64748B),
      description: '',
      icon: LucideIcons.compass,
    ),
  ];

  static String hexFor(String pillar) => switch (pillar.trim().toLowerCase()) {
        'body' => '#EAB308',
        'mind' => '#16A34A',
        'career' => '#0866FF',
        'heart' => '#EF4444',
        _ => '#F8FAFC',
      };

  static MithPillarMeta byName(String? raw) {
    final lower = (raw ?? '').trim().toLowerCase();
    for (final p in all) {
      if (p.name.toLowerCase() == lower) return p;
    }
    return all.last;
  }

  static String? resolveFromName(
    String? raw, {
    String? explicitPillar,
  }) {
    if (explicitPillar != null && explicitPillar.trim().isNotEmpty) {
      for (final p in all) {
        if (p.name.toLowerCase() == explicitPillar.trim().toLowerCase()) {
          return p.name;
        }
      }
    }
    final norm = (raw ?? '').trim().toLowerCase();
    if (norm.isEmpty) return null;
    for (final p in all) {
      if (norm == p.name.toLowerCase()) return p.name;
    }
    if (RegExp(r'health|fitness|nutrition|sleep|gym|water|pushup|plank|body')
        .hasMatch(norm)) {
      return 'Body';
    }
    if (RegExp(r'mind|read|journal|meditat|detox|spiritual|psych|breath|zen|mindful|philo')
        .hasMatch(norm)) {
      return 'Mind';
    }
    if (RegExp(r'career|cod|learn|project|business|idea|tech|\bai\b|\bdsa\b|dbms|college|language')
        .hasMatch(norm)) {
      return 'Career';
    }
    if (RegExp(r'heart|friend|family|social|people|relat|gift|charity')
        .hasMatch(norm)) {
      return 'Heart';
    }
    if (RegExp(r'life|financ|home|travel|hobby|creativ|entertain|shop')
        .hasMatch(norm)) {
      return 'Life';
    }
    return null;
  }
}

/// MithHQ-style Expressive 3 Glossy Surface Card for MithPoint.
class MithGlossyCard extends StatelessWidget {
  const MithGlossyCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.accentBorder,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? accentBorder;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);

    final decoration = BoxDecoration(
      gradient: gradient ??
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    cs.surfaceContainerLow,
                    cs.surface,
                  ]
                : [
                    Colors.white,
                    const Color(0xFFF6F9FF),
                  ],
          ),
      borderRadius: radius,
      border: Border.all(
        color: accentBorder ??
            (isDark
                ? Colors.white.withValues(alpha: 0.09)
                : const Color(0xFF0866FF).withValues(alpha: 0.12)),
        width: 1,
      ),
      boxShadow: isDark
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF0866FF).withValues(alpha: 0.07),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
    );

    final content = Container(
      decoration: decoration,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
            ),
    );

    return content;
  }
}

/// Glossy Blue Gradient Hero Banner inspired by MithHQ.
class MithHeroBanner extends StatelessWidget {
  const MithHeroBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
    this.badgeText,
    this.trailing,
    this.bottom,
    this.colors = const [Color(0xFF1D4ED8), Color(0xFF0866FF), Color(0xFF0284C7)],
  });

  final String title;
  final String subtitle;
  final IconData? icon;
  final String? badgeText;
  final Widget? trailing;
  final Widget? bottom;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badgeText != null) ...[
                      Text(
                        badgeText!.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w800,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (bottom != null) ...[
            const SizedBox(height: 14),
            bottom!,
          ],
        ],
      ),
    );
  }
}

class MithGlassPill extends StatelessWidget {
  const MithGlassPill({
    super.key,
    required this.label,
    this.icon,
    this.onDarkBanner = false,
    this.color,
  });

  final String label;
  final IconData? icon;
  final bool onDarkBanner;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = onDarkBanner ? Colors.white : (color ?? cs.primary);
    final bg = onDarkBanner
        ? Colors.white.withValues(alpha: 0.16)
        : (color ?? cs.primary).withValues(alpha: 0.10);
    final border = onDarkBanner
        ? Colors.white.withValues(alpha: 0.24)
        : (color ?? cs.primary).withValues(alpha: 0.22);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Safe cached thumbnail loader for external Book/Poster/Album URLs (never blocks offline).
class MithCachedCoverImage extends StatelessWidget {
  const MithCachedCoverImage({
    super.key,
    required this.url,
    required this.fallbackIcon,
    this.width = 56,
    this.height = 80,
    this.borderRadius = 10,
    this.accentColor = const Color(0xFF0866FF),
    this.fallbackTitle,
  });

  final String url;
  final IconData fallbackIcon;
  final double width;
  final double height;
  final double borderRadius;
  final Color accentColor;
  final String? fallbackTitle;

  @override
  Widget build(BuildContext context) {
    final cleanUrl = url.trim();
    final radius = BorderRadius.circular(borderRadius);
    final fallback = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accentColor,
            accentColor.withValues(alpha: 0.72),
          ],
        ),
        borderRadius: radius,
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(fallbackIcon, color: Colors.white, size: width < 48 ? 16 : 22),
          if (fallbackTitle != null && fallbackTitle!.isNotEmpty && width >= 54) ...[
            const SizedBox(height: 4),
            Text(
              fallbackTitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
          ],
        ],
      ),
    );

    if (cleanUrl.isEmpty ||
        !(cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'))) {
      return fallback;
    }

    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        cleanUrl,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: radius,
            ),
            alignment: Alignment.center,
            child: Icon(fallbackIcon,
                color: accentColor.withValues(alpha: 0.6), size: 18),
          );
        },
      ),
    );
  }
}
