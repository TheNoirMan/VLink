import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';
import 'package:vlink_core/vlink_core.dart';

import 'admin_navigation.dart';

/// Admin Dashboard matching `stitch-screens/admin/admin-dashboard/Dashboard.html`.
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool loading = true;
  String? error;
  int activeRequests = 0;
  int onlineMechanics = 0;
  int pendingVerificationsCount = 0;
  int cashMismatchCount = 0;
  double todayRevenue = 0;
  List<Map<String, dynamic>> pendingMechanics = const [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final c = Supabase.instance.client;
      final user = c.auth.currentUser;
      if (user == null) throw StateError('not_authenticated');
      final profile = await c
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .single();
      if (profile['role'] != 'admin') throw StateError('not_authorized');

      final openJobs = await c.from('jobs').select('id').inFilter('status', const [
        'requested',
        'accepted',
        'en_route',
        'arrived',
        'inspecting',
        'quoted',
        'in_service',
      ]);
      final onlineMechs = await c
          .from('mechanics')
          .select('user_id')
          .eq('status', 'approved')
          .eq('is_online', true);
      final pendingMechs = await c
          .from('mechanics')
          .select('user_id,shop_name,shop_address,status')
          .eq('status', 'pending')
          .order('created_at', ascending: false)
          .limit(5);
      final flags = await c
          .from('payment_flags')
          .select('id')
          .eq('resolved', false);

      final todayStart = DateTime.now().toUtc();
      final dayIso = DateTime.utc(
        todayStart.year,
        todayStart.month,
        todayStart.day,
      ).toIso8601String();
      final paidToday = await c
          .from('jobs')
          .select('final_amount')
          .inFilter('status', const ['completed', 'paid'])
          .gte('created_at', dayIso);

      var rev = 0.0;
      for (final row in paidToday) {
        rev += (row['final_amount'] as num?)?.toDouble() ?? 0;
      }

      if (mounted) {
        setState(() {
          activeRequests = openJobs.length;
          onlineMechanics = onlineMechs.length;
          pendingMechanics =
              pendingMechs.map((e) => Map<String, dynamic>.from(e)).toList();
          pendingVerificationsCount = pendingMechanics.length;
          cashMismatchCount = flags.length;
          todayRevenue = rev;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Admin dashboard is unavailable.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      currentRoute: '/',
      title: 'Dashboard',
      subtitle: 'Live roadside operations overview',
      headerActions: cashMismatchCount > 0
          ? OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: StitchColors.warningContainer,
                foregroundColor: StitchColors.onWarningContainer,
                side: const BorderSide(color: StitchColors.warning),
                minimumSize: const Size(0, StitchSizes.minButtonHeight),
              ),
              onPressed: () => context.go('/mismatch'),
              icon: const Icon(Icons.warning_amber_rounded, size: 18),
              label: Text('$cashMismatchCount cash mismatches'),
            )
          : IconButton(
              tooltip: 'Refresh',
              onPressed: load,
              icon: const Icon(Icons.refresh),
            ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: AdminCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(error!),
                        const SizedBox(height: StitchSpacing.md),
                        FilledButton.icon(
                          onPressed: load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    padding: const EdgeInsets.all(StitchSpacing.xl),
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final cols = constraints.maxWidth >= 900
                              ? 4
                              : constraints.maxWidth >= 560
                                  ? 2
                                  : 1;
                          return GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: cols,
                            crossAxisSpacing: StitchSpacing.md,
                            mainAxisSpacing: StitchSpacing.md,
                            childAspectRatio: cols == 1 ? 2.8 : 1.7,
                            children: [
                              _KpiCard(
                                label: 'Active requests',
                                value: '$activeRequests',
                                subtitle: 'Currently open jobs',
                                onTap: () => context.go('/requests'),
                              ),
                              _KpiCard(
                                label: 'Online mechanics',
                                value: '$onlineMechanics',
                                subtitle: 'Approved & online now',
                                valueColor: StitchColors.success,
                                onTap: () => context.go('/mechanics'),
                              ),
                              _KpiCard(
                                label: "Today's revenue",
                                value: VLinkFormatters.inr(todayRevenue),
                                subtitle: 'Completed & paid today',
                                onTap: () => context.go('/finance'),
                              ),
                              _KpiCard(
                                label: 'Pending verifications',
                                value: '$pendingVerificationsCount',
                                subtitle: 'Review documents',
                                valueColor: pendingVerificationsCount > 0
                                    ? StitchColors.warning
                                    : StitchColors.onSurface,
                                onTap: () => context.go('/mechanics'),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: StitchSpacing.xl),
                      AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Pending verifications',
                                    style:
                                        Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context.go('/mechanics'),
                                  child: const Text('View all'),
                                ),
                              ],
                            ),
                            const SizedBox(height: StitchSpacing.md),
                            if (pendingMechanics.isEmpty)
                              Text(
                                'No pending mechanic verifications.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              )
                            else
                              for (final m in pendingMechanics) ...[
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    (m['shop_name'] as String?) ??
                                        'Unnamed shop',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  subtitle: Text(
                                    (m['shop_address'] as String?) ??
                                        'No shop address',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                  trailing: AdminStatusBadge.forStatus(
                                    m['status']?.toString() ?? 'pending',
                                  ),
                                  onTap: () => context.go('/mechanics'),
                                ),
                                const Divider(height: 1),
                              ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.subtitle,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;
  final String subtitle;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              color: valueColor ?? StitchColors.onSurface,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
