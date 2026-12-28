import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Notification preferences screen matching `NotificationSettings.html`.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  bool _jobArrival = true;
  bool _quotesReceipts = true;
  bool _supportMessages = true;
  bool _alertSound = true;
  bool _vibration = true;
  bool _pushEnabled = true;
  bool _smsFallback = false;

  @override
  Widget build(BuildContext context) {
    final isPartner = ref.watch(sessionControllerProvider).mechanic != null;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Notifications',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          Text(
            'Service & job updates',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Mechanic accepted & arrival'),
                  subtitle: const Text('Live status when help is on the way'),
                  value: _jobArrival,
                  onChanged: (v) => setState(() => _jobArrival = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Quotes & payment receipts'),
                  subtitle: const Text('Inspection quotes, UPI & cash receipts'),
                  value: _quotesReceipts,
                  onChanged: (v) => setState(() => _quotesReceipts = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Support messages'),
                  subtitle: const Text('Replies from VLink support desk'),
                  value: _supportMessages,
                  onChanged: (v) => setState(() => _supportMessages = v),
                ),
              ],
            ),
          ),
          if (isPartner) ...[
            const SizedBox(height: StitchSpacing.xl),
            Text(
              'Partner job alerts',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: StitchSpacing.sm),
            StitchCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('New-request alert sound'),
                    subtitle: const Text('Loud chime for incoming requests'),
                    value: _alertSound,
                    onChanged: (v) => setState(() => _alertSound = v),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('Vibration'),
                    subtitle: const Text('Vibrate on new roadside requests'),
                    value: _vibration,
                    onChanged: (v) => setState(() => _vibration = v),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: StitchSpacing.xl),
          Text('Channels', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Push notifications'),
                  subtitle: const Text('Instant alerts on this phone'),
                  value: _pushEnabled,
                  onChanged: (v) => setState(() => _pushEnabled = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('SMS fallback'),
                  subtitle: const Text('Send SMS when mobile data is weak'),
                  value: _smsFallback,
                  onChanged: (v) => setState(() => _smsFallback = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
