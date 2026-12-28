import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/main.dart' show themeModeProvider;

/// App theme selection screen (Bright, Dark, System default) matching Stitch UI.
class ThemeScreen extends ConsumerWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themeModeProvider);

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Appearance',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          Text(
            'Choose how VLink looks on your device.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: StitchSpacing.lg),
          _ThemeOptionCard(
            icon: Icons.light_mode_outlined,
            title: 'Bright',
            subtitle: 'Light Stitch surface and high-contrast ink',
            selected: current == ThemeMode.light,
            onTap: () => ref
                .read(themeModeProvider.notifier)
                .setThemeMode(ThemeMode.light),
          ),
          const SizedBox(height: StitchSpacing.md),
          _ThemeOptionCard(
            icon: Icons.dark_mode_outlined,
            title: 'Dark',
            subtitle: 'Low-glare dark surfaces for night driving',
            selected: current == ThemeMode.dark,
            onTap: () => ref
                .read(themeModeProvider.notifier)
                .setThemeMode(ThemeMode.dark),
          ),
          const SizedBox(height: StitchSpacing.md),
          _ThemeOptionCard(
            icon: Icons.brightness_auto_outlined,
            title: 'System default',
            subtitle: 'Follow your device display setting',
            selected: current == ThemeMode.system,
            onTap: () => ref
                .read(themeModeProvider.notifier)
                .setThemeMode(ThemeMode.system),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(StitchRadii.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(StitchSpacing.lg),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(StitchRadii.md),
          border: Border.all(
            color: selected ? scheme.onSurface : scheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
            ),
            const SizedBox(width: StitchSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: StitchSpacing.xs),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
