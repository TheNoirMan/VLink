import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Notifications screen matching `Notifications.html` & `Partner Notifications.html`.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<AppNotification> items = const [];
  RealtimeChannel? channel;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final rows = await client
        .from('notifications')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(50);
    if (!mounted) return;
    setState(() => items = rows.map(AppNotification.fromJson).toList());
    channel ??= client
        .channel('notifications_${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (_) => load(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    channel?.unsubscribe();
    super.dispose();
  }

  Future<void> markRead(AppNotification item) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || item.isRead) return;
    await client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', item.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final unread = items.where((item) => !item.isRead).length;
    final isPartner = ref.watch(sessionControllerProvider).mechanic != null;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: isPartner ? 'Partner notifications' : 'Notifications',
        subtitle: unread == 0 ? 'All caught up' : '$unread unread',
        onBack: () => context.pop(),
        trailing: StitchIconButton(
          icon: Icons.refresh_outlined,
          tooltip: 'Refresh',
          size: StitchSizes.headerIconButton,
          onPressed: load,
        ),
      ),
      body: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(StitchSpacing.pageMargin),
                child: StitchCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.notifications_none_outlined,
                        size: 40,
                        color: StitchColors.onSurfaceMuted,
                      ),
                      const SizedBox(height: StitchSpacing.md),
                      Text(
                        'No notifications yet',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: StitchSpacing.xs),
                      Text(
                        'Job updates, messages, and account alerts will appear here.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(StitchSpacing.pageMargin),
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: StitchSpacing.sm),
              itemBuilder: (context, index) {
                final item = items[index];
                return StitchCard(
                  backgroundColor: item.isRead
                      ? StitchColors.card
                      : StitchColors.primaryContainer,
                  borderColor: item.isRead
                      ? StitchColors.outlineVariant
                      : StitchColors.onPrimary,
                  onTap: () => markRead(item),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: item.isRead
                              ? StitchColors.surfaceSubtle
                              : StitchColors.card,
                          borderRadius: BorderRadius.circular(StitchRadii.md),
                        ),
                        child: Icon(
                          item.isRead
                              ? Icons.notifications_none
                              : Icons.notifications_active_outlined,
                          color: StitchColors.onSurface,
                        ),
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                Text(
                                  VLinkFormatters.timeIst(item.createdAt),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                            if (item.body?.isNotEmpty == true) ...[
                              const SizedBox(height: StitchSpacing.xs),
                              Text(
                                item.body!,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
