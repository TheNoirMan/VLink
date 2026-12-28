import 'package:flutter/material.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';

/// Button visual variants matching Stitch HTML components.
enum StitchButtonVariant {
  primary,
  dark,
  secondary,
  danger,
  dangerOutline,
}

/// Elevated/outlined white card with 12px radius and 1px border.
class StitchCard extends StatelessWidget {
  const StitchCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(StitchSpacing.lg),
    this.backgroundColor,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = backgroundColor ?? scheme.surfaceContainerLowest;
    final border = borderColor ?? scheme.outlineVariant;
    final content = Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        border: Border.all(color: border, width: StitchSizes.borderWidth),
        boxShadow: const [
          BoxShadow(
            color: StitchColors.shadow,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(StitchRadii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        child: content,
      ),
    );
  }
}

/// Action button with 12px radius and minimum height >= 48px.
///
/// Primary variant uses `#85CED1` with `#0F2A2E` text/icons — never white.
class StitchButton extends StatelessWidget {
  const StitchButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = StitchButtonVariant.primary,
    this.minHeight = StitchSizes.minButtonHeight,
    this.fullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final StitchButtonVariant variant;
  final double minHeight;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveHeight = minHeight < StitchSizes.minButtonHeight
        ? StitchSizes.minButtonHeight
        : minHeight;

    final (bg, fg, border) = switch (variant) {
      StitchButtonVariant.primary => (
        scheme.primary,
        scheme.onPrimary,
        scheme.primary,
      ),
      StitchButtonVariant.dark => (
        scheme.onSurface,
        scheme.surface,
        scheme.onSurface,
      ),
      StitchButtonVariant.secondary => (
        scheme.surfaceContainerLowest,
        scheme.onSurface,
        scheme.outline,
      ),
      StitchButtonVariant.danger => (
        scheme.error,
        scheme.onError,
        scheme.error,
      ),
      StitchButtonVariant.dangerOutline => (
        scheme.surfaceContainerLowest,
        scheme.error,
        scheme.error,
      ),
    };

    final textStyle = Theme.of(
      context,
    ).textTheme.labelMedium?.copyWith(color: fg);

    final child = Row(
      mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: StitchSpacing.xs),
        ],
        Flexible(
          child: Text(
            label,
            style: textStyle,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return SizedBox(
      width: fullWidth ? double.infinity : null,
      child: Material(
        color: onPressed == null ? bg.withValues(alpha: 0.6) : bg,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(StitchRadii.md),
          child: Container(
            constraints: BoxConstraints(minHeight: effectiveHeight),
            padding: const EdgeInsets.symmetric(
              horizontal: StitchSpacing.md,
              vertical: StitchSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(StitchRadii.md),
              border: Border.all(
                color: border,
                width: StitchSizes.borderWidth,
              ),
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Square or circular icon button (minimum 44x44 / 48x48) with 1px outline.
class StitchIconButton extends StatelessWidget {
  const StitchIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = StitchSizes.iconButton,
    this.isPill = false,
    this.showBadgeDot = false,
    this.backgroundColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;
  final bool isPill;
  final bool showBadgeDot;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final radius = isPill ? StitchRadii.pill : StitchRadii.md;
    final bg = backgroundColor ?? StitchColors.card;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                  width: StitchSizes.borderWidth,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: StitchColors.shadow,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  if (showBadgeDot)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: Container(
                        width: StitchSizes.dotIndicator,
                        height: StitchSizes.dotIndicator,
                        decoration: BoxDecoration(
                          color: StitchColors.danger,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: StitchColors.card,
                            width: 2,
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
    );
  }
}

/// Pill-shaped map filter chip (selected: `#85CED1` + `#0F2A2E` border).
class StitchFilterChip extends StatelessWidget {
  const StitchFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? StitchColors.primary : StitchColors.card;
    final fg = selected ? StitchColors.onPrimary : StitchColors.onCard;
    final border = selected ? StitchColors.onPrimary : StitchColors.outline;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(StitchRadii.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(StitchRadii.pill),
        child: Container(
          constraints: const BoxConstraints(minHeight: StitchSizes.chipHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: StitchSpacing.lg,
            vertical: StitchSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(StitchRadii.pill),
            border: Border.all(color: border, width: StitchSizes.borderWidth),
            boxShadow: const [
              BoxShadow(
                color: StitchColors.shadow,
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: StitchSpacing.xs),
              ],
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped status badge using semantic container colors.
class StitchStatusBadge extends StatelessWidget {
  const StitchStatusBadge({
    super.key,
    required this.label,
    this.icon,
    this.backgroundColor = StitchColors.primaryContainer,
    this.foregroundColor = StitchColors.onPrimaryContainer,
    this.borderColor,
  });

  final String label;
  final IconData? icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: StitchSpacing.sm,
        vertical: StitchSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(StitchRadii.pill),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: StitchSizes.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: StitchSpacing.xs),
          ],
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: foregroundColor),
          ),
        ],
      ),
    );
  }
}

/// Item descriptor for [StitchFloatingNavBar].
class StitchNavItem {
  const StitchNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Floating pill bottom navigation bar matching `HomeNoActive.html` & `JobsHome.html`.
class StitchFloatingNavBar extends StatelessWidget {
  const StitchFloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<StitchNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(StitchSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(StitchRadii.pill),
        border: Border.all(
          color: scheme.outline,
          width: StitchSizes.borderWidth,
        ),
        boxShadow: const [
          BoxShadow(
            color: StitchColors.shadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: StitchSpacing.xs),
            Expanded(
              child: _NavPillItem(
                item: items[i],
                selected: i == currentIndex,
                onTap: () => onTap(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavPillItem extends StatelessWidget {
  const _NavPillItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final StitchNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected ? scheme.primaryContainer : Colors.transparent;
    final fg = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(StitchRadii.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(StitchRadii.pill),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: StitchSizes.navItemMinHeight,
          ),
          padding: const EdgeInsets.symmetric(vertical: StitchSpacing.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? item.selectedIcon : item.icon,
                size: 20,
                color: fg,
              ),
              const SizedBox(height: StitchSpacing.xs),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sticky top header with optional back button, title, subtitle, and trailing widget.
class StitchStickyHeader extends StatelessWidget {
  const StitchStickyHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(
        horizontal: StitchSpacing.pageMargin,
        vertical: StitchSpacing.md,
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            StitchIconButton(
              icon: Icons.arrow_back,
              tooltip: 'Back',
              onPressed: onBack!,
              size: StitchSizes.headerIconButton,
            ),
            const SizedBox(width: StitchSpacing.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: StitchSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// SafeArea-wrapped page scaffold with optional sticky header and bottom bar.
class StitchScaffold extends StatelessWidget {
  const StitchScaffold({
    super.key,
    required this.body,
    this.header,
    this.bottomBar,
    this.backgroundColor,
  });

  final Widget body;
  final Widget? header;
  final Widget? bottomBar;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: backgroundColor ?? scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            ?header,
            Expanded(child: body),
            ?bottomBar,
          ],
        ),
      ),
    );
  }
}

/// Labeled text field with 12px radius and minimum height 48px.
class StitchTextField extends StatefulWidget {
  const StitchTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.keyboardType,
    this.obscureText = false,
    this.prefixIcon,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final TextInputType? keyboardType;
  final bool obscureText;
  final IconData? prefixIcon;
  final String? Function(String?)? validator;

  @override
  State<StitchTextField> createState() => _StitchTextFieldState();
}

class _StitchTextFieldState extends State<StitchTextField> {
  late bool _obscured;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: StitchSpacing.xs),
        TextFormField(
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          obscureText: _obscured,
          validator: widget.validator,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: StitchColors.onSurface,
          ),
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, color: StitchColors.onSurfaceMuted)
                : null,
            suffixIcon: widget.obscureText
                ? IconButton(
                    tooltip: _obscured ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscured = !_obscured),
                    icon: Icon(
                      _obscured
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: StitchColors.onSurfaceMuted,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// VLink 3-facet green V mark + wordmark used in the Last Vehicle Service card.
class StitchVLinkBrandMark extends StatelessWidget {
  const StitchVLinkBrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(24, 20),
          painter: _VLinkMarkPainter(),
        ),
        const SizedBox(width: StitchSpacing.xs),
        Text(
          'Link',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _VLinkMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40;
    final sy = size.height / 34;

    final left = Path()
      ..moveTo(4 * sx, 5 * sy)
      ..lineTo(14.5 * sx, 29 * sy)
      ..lineTo(20.5 * sx, 16 * sy)
      ..lineTo(15 * sx, 5 * sy)
      ..close();
    canvas.drawPath(left, Paint()..color = StitchColors.brandGreenLight);

    final bottom = Path()
      ..moveTo(14.5 * sx, 29 * sy)
      ..lineTo(20.5 * sx, 16 * sy)
      ..lineTo(25 * sx, 26 * sy)
      ..lineTo(19.5 * sx, 31 * sy)
      ..close();
    canvas.drawPath(bottom, Paint()..color = StitchColors.success);

    final right = Path()
      ..moveTo(25 * sx, 26 * sy)
      ..lineTo(36 * sx, 5 * sy)
      ..lineTo(25 * sx, 5 * sy)
      ..lineTo(18.5 * sx, 19.5 * sy)
      ..close();
    canvas.drawPath(right, Paint()..color = StitchColors.brandGreenDark);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
