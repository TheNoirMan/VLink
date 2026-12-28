import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

import 'admin_navigation.dart';

class AdminAudit extends StatefulWidget {
  const AdminAudit({super.key});

  @override
  State<AdminAudit> createState() => _AdminAuditState();
}

class _AdminAuditState extends State<AdminAudit> {
  List<Map<String, dynamic>> rows = const [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Supabase.instance.client
          .from('admin_actions')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      if (mounted) {
        setState(() {
          rows = r.map((e) => Map<String, dynamic>.from(e)).toList();
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      currentRoute: '/audit',
      title: 'Audit log',
      subtitle: 'Administrative actions and review history',
      headerActions: IconButton(
        tooltip: 'Refresh',
        onPressed: load,
        icon: const Icon(Icons.refresh),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: rows.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(StitchSpacing.xl),
                      children: const [
                        AdminCard(child: Text('No audit events yet.')),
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
                                  leading: const Icon(Icons.history_outlined),
                                  title: Text(
                                    rows[i]['action']?.toString() ?? 'Action',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  subtitle: Text(
                                    '${rows[i]['target_type'] ?? ''} ${rows[i]['target_id'] ?? ''}',
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                  trailing: Text(
                                    (rows[i]['created_at'] ?? '')
                                        .toString()
                                        .split('T')
                                        .first,
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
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
