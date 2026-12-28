import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Partner Profile screen matching `PartnerProfile.html`.
class MechanicProfileScreen extends ConsumerStatefulWidget {
  const MechanicProfileScreen({super.key});

  @override
  ConsumerState<MechanicProfileScreen> createState() =>
      _MechanicProfileScreenState();
}

class _MechanicProfileScreenState extends ConsumerState<MechanicProfileScreen> {
  List<Map<String, dynamic>> reviews = const [];
  final reply = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  @override
  void dispose() {
    reply.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final c = ref.read(supabaseClientProvider);
    final id = c?.auth.currentUser?.id;
    if (c == null || id == null) return;
    final r = await c
        .from('reviews')
        .select()
        .eq('mechanic_id', id)
        .order('created_at', ascending: false);
    if (mounted) {
      setState(
        () => reviews = r.map((e) => Map<String, dynamic>.from(e)).toList(),
      );
    }
  }

  Future<void> send(String id) async {
    final c = ref.read(supabaseClientProvider);
    if (c == null || reply.text.trim().isEmpty) return;
    await c.rpc<dynamic>(
      'reply_to_review',
      params: {'p_review_id': id, 'p_reply': reply.text.trim()},
    );
    reply.clear();
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final mechanic = session.mechanic;
    final profile = session.profile;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Profile',
        subtitle: mechanic?.shopName ?? 'Partner profile',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchIconButton(
              icon: Icons.notifications_outlined,
              tooltip: 'Notifications',
              size: StitchSizes.headerIconButton,
              onPressed: () => context.push('/notifications'),
            ),
            const SizedBox(width: StitchSpacing.sm),
            StitchIconButton(
              icon: Icons.settings_outlined,
              tooltip: 'Settings',
              size: StitchSizes.headerIconButton,
              onPressed: () => context.push('/settings'),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            child: Row(
              children: [
                VAvatar(
                  name: mechanic?.shopName ?? profile?.fullName ?? 'Partner',
                  size: 56,
                  verified: mechanic?.status == MechanicStatus.approved,
                ),
                const SizedBox(width: StitchSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile?.fullName ?? 'Partner',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        mechanic?.shopName ?? 'Workshop',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: StitchSpacing.xs),
                      StitchStatusBadge(
                        label: mechanic?.status == MechanicStatus.approved
                            ? 'Verified'
                            : (mechanic?.status.wireValue ?? 'Pending'),
                        backgroundColor:
                            mechanic?.status == MechanicStatus.approved
                                ? StitchColors.successContainer
                                : StitchColors.warningContainer,
                        foregroundColor:
                            mechanic?.status == MechanicStatus.approved
                                ? StitchColors.onSuccessContainer
                                : StitchColors.onWarningContainer,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.md),
          StitchCard(
            child: Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    value: (mechanic?.ratingAvg ?? 0).toStringAsFixed(1),
                    label: 'Rating',
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    value: '${mechanic?.ratingCount ?? 0}',
                    label: 'Reviews',
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    value: '${mechanic?.completedJobsCount ?? 0}',
                    label: 'Jobs',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.storefront_outlined),
                  title: const Text('Shop profile & location'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/mechanic/profile/shop'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.price_change_outlined),
                  title: const Text('My rates'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/mechanic/rates'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.folder_copy_outlined),
                  title: const Text('Documents & verification'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/mechanic/profile/documents'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('Settings & policies'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/settings'),
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchButton(
            label: VLinkLocalizations.of(context).signOut,
            icon: Icons.logout,
            variant: StitchButtonVariant.secondary,
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
          const SizedBox(height: StitchSpacing.xl),
          Text(
            'Customer reviews',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: StitchSpacing.sm),
          if (reviews.isEmpty)
            const StitchCard(child: Text('No customer reviews yet.'))
          else
            for (final r in reviews) ...[
              StitchCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.star,
                          size: 18,
                          color: StitchColors.warning,
                        ),
                        const SizedBox(width: StitchSpacing.xs),
                        Text(
                          '${r['rating'] ?? 0}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    if (r['comment'] != null) ...[
                      const SizedBox(height: StitchSpacing.xs),
                      Text(
                        r['comment'].toString(),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (r['mechanic_reply'] != null) ...[
                      const SizedBox(height: StitchSpacing.sm),
                      Text(
                        'Your reply: ${r['mechanic_reply']}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ] else ...[
                      const SizedBox(height: StitchSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: reply,
                              decoration: const InputDecoration(
                                hintText: 'Write a reply...',
                              ),
                            ),
                          ),
                          const SizedBox(width: StitchSpacing.sm),
                          StitchIconButton(
                            icon: Icons.send,
                            tooltip: 'Send reply',
                            onPressed: () => send(r['id'].toString()),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.sm),
            ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: Theme.of(context).textTheme.headlineMedium),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
