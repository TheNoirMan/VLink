import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/main.dart' show localeProvider;

/// Settings screen matching `CustomerSettings.html` and `PartnerSettings.html`.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool notifications = true;
  bool alertSound = true;

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final locale = ref.watch(localeProvider);
    final session = ref.watch(sessionControllerProvider);
    final isPartner = session.mechanic != null;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Settings',
        subtitle: isPartner ? 'Partner preferences' : 'Account & preferences',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          Text('Account', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (isPartner) ...[
                  _SettingsRow(
                    icon: Icons.storefront_outlined,
                    title: 'Shop details',
                    subtitle: session.mechanic?.shopName ?? 'Manage shop',
                    onTap: () => context.push('/mechanic/profile/shop'),
                  ),
                  const Divider(height: 1),
                  _SettingsRow(
                    icon: Icons.badge_outlined,
                    title: 'Documents',
                    subtitle: session.mechanic?.status.wireValue ?? 'Status',
                    onTap: () => context.push('/mechanic/profile/documents'),
                  ),
                ] else ...[
                  _SettingsRow(
                    icon: Icons.person_outline,
                    title: 'Edit profile',
                    subtitle: session.profile?.fullName ?? 'Name & phone',
                    onTap: () => context.push('/customer/profile/edit'),
                  ),
                  const Divider(height: 1),
                  _SettingsRow(
                    icon: Icons.directions_car_outlined,
                    title: 'My vehicles',
                    subtitle: 'Manage saved bikes & cars',
                    onTap: () => context.push(AppRoutes.vehicles),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.xl),
          Text('Preferences', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SettingsRow(
                  icon: Icons.translate_outlined,
                  title: 'Language',
                  subtitle: locale.languageCode == 'ta'
                      ? 'தமிழ் (Tamil)'
                      : 'English',
                  onTap: () => ref.read(localeProvider.notifier).toggle(),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.notifications_outlined,
                    color: StitchColors.onSurface,
                  ),
                  title: const Text('Notifications'),
                  subtitle: const Text('Job & payment alerts'),
                  value: notifications,
                  onChanged: (v) => setState(() => notifications = v),
                ),
                if (isPartner) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(
                      Icons.volume_up_outlined,
                      color: StitchColors.onSurface,
                    ),
                    title: const Text('New-request alert sound'),
                    value: alertSound,
                    onChanged: (v) => setState(() => alertSound = v),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.xl),
          Text(
            'Support & legal',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SettingsRow(
                  icon: Icons.help_outline,
                  title: 'Help & support',
                  onTap: () => context.push('/support'),
                ),
                const Divider(height: 1),
                _SettingsRow(
                  icon: Icons.policy_outlined,
                  title: 'Cancellation & refund policies',
                  onTap: () => context.push('/settings/policies'),
                ),
                const Divider(height: 1),
                _SettingsRow(
                  icon: Icons.description_outlined,
                  title: 'Terms of Service',
                  onTap: () => context.push('/settings/terms'),
                ),
                const Divider(height: 1),
                _SettingsRow(
                  icon: Icons.shield_outlined,
                  title: 'Privacy Policy',
                  onTap: () => context.push('/settings/privacy'),
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.xl),
          StitchButton(
            label: l10n.signOut,
            icon: Icons.logout,
            variant: StitchButtonVariant.dangerOutline,
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
          const SizedBox(height: StitchSpacing.md),
          Center(
            child: Text(
              'VLink v1.0.0',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: StitchColors.onSurface),
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: Theme.of(context).textTheme.labelSmall),
      trailing: const Icon(
        Icons.chevron_right,
        color: StitchColors.onSurfaceMuted,
      ),
      onTap: onTap,
    );
  }
}
