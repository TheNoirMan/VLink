import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

/// Shared responsive shell for all authenticated Admin pages:
/// persistent left sidebar on desktop (>= 900px) and Drawer on narrow windows.
class AdminShell extends StatelessWidget {
  const AdminShell({
    super.key,
    required this.currentRoute,
    required this.title,
    this.subtitle,
    this.headerActions,
    required this.body,
  });

  final String currentRoute;
  final String title;
  final String? subtitle;
  final Widget? headerActions;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;

    return Scaffold(
      backgroundColor: scheme.surface,
      drawer: isDesktop ? null : Drawer(child: _AdminSidebar(currentRoute: currentRoute)),
      appBar: isDesktop
          ? null
          : AppBar(
              backgroundColor: scheme.surfaceContainerLowest,
              title: Text(title),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(height: 1, color: scheme.outlineVariant),
              ),
            ),
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDesktop)
              SizedBox(
                width: 248,
                child: _AdminSidebar(currentRoute: currentRoute),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: StitchSpacing.xl,
                      vertical: StitchSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border(
                        bottom: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: StitchSpacing.md,
                      runSpacing: StitchSpacing.sm,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.headlineLarge,
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: StitchSpacing.xs),
                              Text(
                                subtitle!,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                        ?headerActions,
                      ],
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminSidebar extends StatelessWidget {
  const _AdminSidebar({required this.currentRoute});

  final String currentRoute;

  @override
  Widget build(BuildContext context) {
    final email =
        Supabase.instance.client.auth.currentUser?.email ?? 'Admin user';

    const items = <(String, IconData, String)>[
      ('Dashboard', Icons.dashboard_outlined, '/'),
      ('Mechanics', Icons.build_outlined, '/mechanics'),
      ('Requests', Icons.assignment_outlined, '/requests'),
      ('Payments', Icons.payments_outlined, '/finance'),
      ('Cash mismatches', Icons.account_balance_outlined, '/mismatch'),
      ('Customers', Icons.group_outlined, '/customers'),
      ('Reviews', Icons.rate_review_outlined, '/reviews'),
      ('Support inbox', Icons.support_agent_outlined, '/support'),
      ('Services & prices', Icons.price_change_outlined, '/services'),
      ('Audit log', Icons.fact_check_outlined, '/audit'),
      ('Settings', Icons.settings_outlined, '/settings'),
    ];

    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(StitchSpacing.lg),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: StitchColors.primary,
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                    border: Border.all(color: StitchColors.onPrimary),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'V',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: StitchColors.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: StitchSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VLink Admin',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Operations',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(StitchSpacing.sm),
              children: [
                for (final item in items)
                  _NavTile(
                    label: item.$1,
                    icon: item.$2,
                    active: currentRoute == item.$3,
                    onTap: () {
                      if (Scaffold.maybeOf(context)?.isDrawerOpen == true) {
                        Navigator.of(context).pop();
                      }
                      context.go(item.$3);
                    },
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(StitchSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Text(
                        'Administrator',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sign out',
                  onPressed: () async {
                    await Supabase.instance.client.auth.signOut();
                    if (context.mounted) context.go('/login');
                  },
                  icon: const Icon(
                    Icons.logout,
                    color: StitchColors.onSurfaceMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StitchSpacing.xs),
      child: Material(
        color: active ? StitchColors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(StitchRadii.md),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: StitchSizes.minButtonHeight,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: StitchSpacing.md,
              vertical: StitchSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active
                      ? StitchColors.onPrimaryContainer
                      : StitchColors.onSurfaceMuted,
                ),
                const SizedBox(width: StitchSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: active
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared Admin card matching Stitch `bg-card rounded-md border-outline-variant`.
class AdminCard extends StatelessWidget {
  const AdminCard({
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
    final content = Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        border: Border.all(
          color: borderColor ?? scheme.outlineVariant,
        ),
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

/// Pill-shaped status badge for Admin tables and cards.
class AdminStatusBadge extends StatelessWidget {
  const AdminStatusBadge({
    super.key,
    required this.label,
    this.backgroundColor = StitchColors.primaryContainer,
    this.foregroundColor = StitchColors.onPrimaryContainer,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  factory AdminStatusBadge.forStatus(String status) {
    final s = status.toLowerCase();
    if (s == 'approved' ||
        s == 'completed' ||
        s == 'paid' ||
        s == 'active' ||
        s == 'published' ||
        s == 'resolved') {
      return AdminStatusBadge(
        label: status,
        backgroundColor: StitchColors.successContainer,
        foregroundColor: StitchColors.onSuccessContainer,
      );
    }
    if (s == 'rejected' ||
        s == 'suspended' ||
        s == 'cancelled' ||
        s == 'failed' ||
        s == 'blocked' ||
        s == 'flagged' ||
        s == 'hidden') {
      return AdminStatusBadge(
        label: status,
        backgroundColor: StitchColors.dangerContainer,
        foregroundColor: StitchColors.onDangerContainer,
      );
    }
    return AdminStatusBadge(
      label: status,
      backgroundColor: StitchColors.warningContainer,
      foregroundColor: StitchColors.onWarningContainer,
    );
  }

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
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: foregroundColor),
      ),
    );
  }
}
