import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';

/// Base card surface with Level 1 shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.backgroundColor = AppColors.white,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: radius,
        border: Border.all(color: AppColors.border),
        boxShadow: Shadows.level1,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding ?? const EdgeInsets.all(Gap.lg), child: child),
        ),
      ),
    );
  }
}

/// Uppercase section label (12px semibold).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.24,
            color: AppColors.gray,
          ),
    );
  }
}

/// Shared minimal confirmation dialog ensuring every confirmation flow
/// (Sign Out, Discard Changes, Swap Seats, Remove Student) has identical styling.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AppConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return result ?? false;
}

class AppConfirmDialog extends StatelessWidget {
  const AppConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Gap.xl),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.dialog),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: t.titleLarge?.copyWith(color: AppColors.ink)),
            const SizedBox(height: Gap.sm),
            Text(message, style: t.bodyMedium?.copyWith(color: AppColors.gray, height: 1.5)),
            const SizedBox(height: Gap.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(cancelLabel),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: destructive ? AppColors.error : AppColors.action,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 40,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String name;
  final String? photoUrl;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;

  static ImageProvider? resolveImage(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith('data:image/')) {
      final comma = trimmed.indexOf(',');
      if (comma != -1) {
        try {
          return MemoryImage(base64Decode(trimmed.substring(comma + 1)));
        } catch (_) {
          return null;
        }
      }
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return NetworkImage(trimmed);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final image = resolveImage(photoUrl);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: backgroundColor ?? AppColors.surfaceMuted,
      foregroundImage: image,
      onForegroundImageError: image == null ? null : (_, _) {},
      child: Text(
        Fmt.initials(name),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w600,
          color: foregroundColor ?? AppColors.ink,
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

enum BadgeTone { success, warning, info, neutral, error }

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, this.tone = BadgeTone.neutral});

  final String label;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.success => (AppColors.successBg, AppColors.success),
      BadgeTone.warning => (AppColors.warningBg, AppColors.warning),
      BadgeTone.info => (AppColors.infoBg, AppColors.blue),
      BadgeTone.error => (AppColors.errorBg, AppColors.error),
      BadgeTone.neutral => (AppColors.surfaceMuted, AppColors.gray),
    };
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      heightFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm + 2, vertical: Gap.xs),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg, height: 1.2),
        ),
      ),
    );
  }
}

/// Quiet empty / error placeholder used inside lists and placeholder screens.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xxl, horizontal: Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: AppColors.grayTertiary),
            const SizedBox(height: Gap.md),
            Text(title, style: t.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Gap.xs),
              Text(message!, style: t.bodySmall, textAlign: TextAlign.center),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: Gap.sm),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Caps horizontal measure on wide landscape/tablet screens so forms, profile,
/// and settings remain comfortable to scan.
class ReadableContent extends StatelessWidget {
  const ReadableContent({super.key, required this.child, this.maxWidth = 560});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Quiet pulsing skeleton placeholder block that respects reduced-motion settings.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = Radii.input,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  bool get _shouldAnimate {
    if (!mounted) return false;
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    return !bindingName.contains('Test') && !MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shouldAnimate) {
      if (!_ctrl.isAnimating) _ctrl.repeat(reverse: true);
    } else if (_ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0.5;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final alpha = 0.65 + (_ctrl.value * 0.35);
        return Opacity(
          opacity: alpha.clamp(0.5, 1.0),
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          ),
        );
      },
    );
  }
}

/// Lightweight skeleton cards shown while Home, Dashboard, or Exams load.
class ExamCardSkeletonList extends StatelessWidget {
  const ExamCardSkeletonList({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < itemCount; i++) ...[
            if (i > 0) const SizedBox(height: Gap.md),
            Container(
              padding: const EdgeInsets.all(Gap.lg),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: AppColors.divider),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 84, height: 14, radius: 4),
                  SizedBox(height: Gap.sm),
                  SkeletonBox(width: 210, height: 18, radius: 4),
                  SizedBox(height: Gap.sm),
                  SkeletonBox(width: 150, height: 12, radius: 4),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared pill search bar used across seat map and absentee screens.
class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    required this.controller,
    required this.query,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
    this.fieldKey,
    this.clearButtonKey,
    this.autofocus = false,
    this.textInputAction = TextInputAction.search,
    this.showMatchCount = false,
    this.matchCount = 0,
    this.clearTooltip = 'Clear search',
  });

  final TextEditingController controller;
  final String query;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final Key? fieldKey;
  final Key? clearButtonKey;
  final bool autofocus;
  final TextInputAction textInputAction;
  final bool showMatchCount;
  final int matchCount;
  final String clearTooltip;

  @override
  Widget build(BuildContext context) {
    final hasQuery = query.trim().isNotEmpty;
    final pillBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.pill),
      borderSide: const BorderSide(color: AppColors.border, width: 1),
    );
    final pillFocusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.pill),
      borderSide: const BorderSide(color: AppColors.ink, width: 2),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(Radii.pill),
        boxShadow: Shadows.level1,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: TextField(
          key: fieldKey,
          controller: controller,
          autofocus: autofocus,
          onChanged: onChanged,
          textInputAction: textInputAction,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.gray),
            isDense: true,
            filled: true,
            fillColor: AppColors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            border: pillBorder,
            enabledBorder: pillBorder,
            focusedBorder: pillFocusedBorder,
            suffixIcon: hasQuery
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showMatchCount)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: matchCount > 0
                                  ? AppColors.action.withValues(alpha: 0.12)
                                  : AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Text(
                              matchCount == 0
                                  ? 'No match'
                                  : (matchCount == 1 ? '1 match' : '$matchCount matches'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: matchCount > 0 ? AppColors.action : AppColors.gray,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        key: clearButtonKey,
                        tooltip: clearTooltip,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.gray),
                        onPressed: onClear,
                      ),
                    ],
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Circular skeleton placeholder matching avatars, FABs, and chart rings.
class SkeletonCircle extends StatelessWidget {
  const SkeletonCircle({
    super.key,
    required this.size,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: size,
      height: size,
      radius: Radii.pill,
    );
  }
}

/// Small key/value row used in profile & exam details.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.gray),
          const SizedBox(width: Gap.lg),
          Text(label, style: t.bodyMedium?.copyWith(color: AppColors.gray)),
          const SizedBox(width: Gap.lg),
          Expanded(
            child: Text(value, style: t.bodyMedium, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}
