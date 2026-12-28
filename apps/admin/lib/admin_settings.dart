import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

import 'admin_navigation.dart';
import 'main.dart' show adminLocaleProvider, adminThemeModeProvider;

/// Admin Settings matching `stitch-screens/admin/admin-settings/Settings.html`.
class AdminSettings extends ConsumerStatefulWidget {
  const AdminSettings({super.key});

  @override
  ConsumerState<AdminSettings> createState() => _AdminSettingsState();
}

class _AdminSettingsState extends ConsumerState<AdminSettings> {
  final _commissionCtrl = TextEditingController();
  final _feeBaseCtrl = TextEditingController();
  final _feePerKmCtrl = TextEditingController();
  final _feeCapCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _commissionCtrl.dispose();
    _feeBaseCtrl.dispose();
    _feePerKmCtrl.dispose();
    _feeCapCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final rows = await Supabase.instance.client
          .from('app_settings')
          .select('key,value');
      final map = <String, String>{};
      for (final r in rows) {
        final k = r['key']?.toString();
        if (k != null) map[k] = r['value']?.toString() ?? '';
      }
      if (!mounted) return;
      setState(() {
        _commissionCtrl.text = map['default_commission_pct'] ?? '';
        _feeBaseCtrl.text = map['cancel_fee_base'] ?? '';
        _feePerKmCtrl.text = map['cancel_fee_per_km'] ?? '';
        _feeCapCtrl.text = map['cancel_fee_cap'] ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final c = Supabase.instance.client;
      final updates = <String, num?>{
        'default_commission_pct': num.tryParse(_commissionCtrl.text.trim()),
        'cancel_fee_base': num.tryParse(_feeBaseCtrl.text.trim()),
        'cancel_fee_per_km': num.tryParse(_feePerKmCtrl.text.trim()),
        'cancel_fee_cap': num.tryParse(_feeCapCtrl.text.trim()),
      };
      for (final entry in updates.entries) {
        if (entry.value != null) {
          await c
              .from('app_settings')
              .update({'value': entry.value})
              .eq('key', entry.key);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Platform settings saved.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save settings.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;

    return AdminShell(
      currentRoute: '/settings',
      title: 'Platform settings',
      subtitle: 'Configure commission, convenience fees, and account security',
      headerActions: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, StitchSizes.minButtonHeight),
        ),
        onPressed: _loading || _saving ? null : _saveSettings,
        child: Text(_saving ? 'Saving...' : 'Save changes'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(StitchSpacing.xl),
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Commission & convenience fee',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: StitchSpacing.lg),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _commissionCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Default commission (%)',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: StitchSpacing.md),
                                Expanded(
                                  child: TextField(
                                    controller: _feeBaseCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Cancel fee base (₹)',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: StitchSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _feePerKmCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Convenience fee per km (₹)',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: StitchSpacing.md),
                                Expanded(
                                  child: TextField(
                                    controller: _feeCapCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Cancel fee cap (₹)',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: StitchSpacing.xl),
                      AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Appearance & language',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: StitchSpacing.md),
                            Text(
                              'Theme',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: StitchSpacing.xs),
                            SegmentedButton<ThemeMode>(
                              segments: const [
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  icon: Icon(Icons.light_mode_outlined),
                                  label: Text('Bright'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  icon: Icon(Icons.dark_mode_outlined),
                                  label: Text('Dark'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  icon: Icon(Icons.brightness_auto_outlined),
                                  label: Text('System'),
                                ),
                              ],
                              selected: {ref.watch(adminThemeModeProvider)},
                              onSelectionChanged: (s) => ref
                                  .read(adminThemeModeProvider.notifier)
                                  .setThemeMode(s.first),
                            ),
                            const SizedBox(height: StitchSpacing.lg),
                            Text(
                              'Language',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: StitchSpacing.xs),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'en',
                                  label: Text('English'),
                                ),
                                ButtonSegment(
                                  value: 'ta',
                                  label: Text('தமிழ்'),
                                ),
                                ButtonSegment(
                                  value: 'te',
                                  label: Text('తెలుగు'),
                                ),
                              ],
                              selected: {
                                ref.watch(adminLocaleProvider).languageCode,
                              },
                              onSelectionChanged: (s) => ref
                                  .read(adminLocaleProvider.notifier)
                                  .setLocale(Locale(s.first)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: StitchSpacing.xl),
                      AdminCard(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.admin_panel_settings_outlined),
                          title: Text(user?.email ?? 'Signed-in administrator'),
                          subtitle: const Text('Administrator session'),
                          trailing: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () async {
                              await Supabase.instance.client.auth.signOut();
                              if (context.mounted) context.go('/login');
                            },
                            icon: const Icon(Icons.logout, size: 18),
                            label: const Text('Sign out'),
                          ),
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
