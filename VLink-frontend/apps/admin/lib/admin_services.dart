import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';
import 'package:vlink_core/vlink_core.dart';

import 'admin_navigation.dart';

class AdminServices extends StatefulWidget {
  const AdminServices({super.key});

  @override
  State<AdminServices> createState() => _AdminServicesState();
}

class _AdminServicesState extends State<AdminServices> {
  List<Map<String, dynamic>> rows = const [];
  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await Supabase.instance.client
          .from('service_price_bands')
          .select('*, service:services(name,requires_quote)')
          .order('service_id');
      if (mounted) {
        setState(() {
          rows = result.map((e) => Map<String, dynamic>.from(e)).toList();
          loading = false;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      currentRoute: '/services',
      title: 'Services & price bands',
      subtitle: 'Approved service pricing bands',
      headerActions: IconButton(
        tooltip: 'Refresh',
        onPressed: load,
        icon: const Icon(Icons.refresh),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: failed
                  ? Center(
                      child: AdminCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Could not load price bands.'),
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
                  : rows.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(StitchSpacing.xl),
                          children: const [
                            AdminCard(child: Text('No price bands configured.')),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(StitchSpacing.xl),
                          children: [
                            AdminCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (var i = 0; i < rows.length; i++) ...[
                                    ListTile(
                                      leading: const Icon(
                                        Icons.price_change_outlined,
                                      ),
                                      title: Text(
                                        (rows[i]['service'] as Map?)?['name']
                                                ?.toString() ??
                                            'Service ${rows[i]['service_id'] ?? '—'}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      subtitle: Text(
                                        '${rows[i]['vehicle_type'] ?? 'all'} · ${VLinkFormatters.inr((rows[i]['min_price'] as num?)?.toDouble() ?? 0)} – ${VLinkFormatters.inr((rows[i]['max_price'] as num?)?.toDouble() ?? 0)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                      trailing: AdminStatusBadge.forStatus(
                                        rows[i]['is_active'] == false
                                            ? 'Paused'
                                            : 'Active',
                                      ),
                                    ),
                                    if (i < rows.length - 1)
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
