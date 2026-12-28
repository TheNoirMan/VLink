import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

final welcomePermissionsRequesterProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    await [Permission.locationWhenInUse, Permission.notification].request();
  },
);

/// Welcome & Permissions explanation screen styled with Stitch Outdoor Light tokens.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _submitting = false;

  Future<void> _continue() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(welcomePermissionsRequesterProvider)();
    } catch (_) {
      // Proceed cleanly to Sign-In even if permissions are declined.
    }
    if (!mounted) return;
    ref.read(sessionControllerProvider.notifier).completeWelcome();
    setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);

    return StitchScaffold(
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: _submitting ? 'Continuing...' : 'Continue',
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: _submitting ? null : _continue,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(StitchSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: StitchSizes.iconButton,
                  height: StitchSizes.iconButton,
                  decoration: BoxDecoration(
                    color: StitchColors.primary,
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                    border: Border.all(color: StitchColors.onPrimary),
                  ),
                  child: const Icon(
                    Icons.build_circle_outlined,
                    color: StitchColors.onPrimary,
                  ),
                ),
                const SizedBox(width: StitchSpacing.md),
                Text(
                  l10n.appTitle,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ],
            ),
            const SizedBox(height: StitchSpacing.xl),
            Text(
              'Help for your bike or car, nearby',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: StitchSpacing.sm),
            Text(
              'Verified mechanics, petrol bunks, and EV charging across Chennai and Sriperumbudur.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: StitchSpacing.xl),
            StitchCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.my_location,
                        color: StitchColors.onSurface,
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Text(
                          'Location is used to show nearby workshops and share your pickup pin.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: StitchSpacing.lg),
                  Row(
                    children: [
                      const Icon(
                        Icons.notifications_outlined,
                        color: StitchColors.onSurface,
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Text(
                          'Notifications alert you when a mechanic accepts or arrives.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
