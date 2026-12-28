import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vlink_core/stitch_theme.dart';
import 'package:vlink_core/vlink_core.dart';

import 'admin_navigation.dart';

/// Admin Finance & Mismatch Review screen matching `PaymentsPayouts.html`
/// and `MismatchReview.html`.
class AdminFinance extends StatefulWidget {
  const AdminFinance({super.key, this.initialMismatchOnly = false});

  final bool initialMismatchOnly;

  @override
  State<AdminFinance> createState() => _AdminFinanceState();
}

class _AdminFinanceState extends State<AdminFinance> {
  late bool _mismatchOnly;
  List<Map<String, dynamic>> fees = const [];
  List<Map<String, dynamic>> flags = const [];
  List<Map<String, dynamic>> payouts = const [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _mismatchOnly = widget.initialMismatchOnly;
    load();
  }

  @override
  void didUpdateWidget(covariant AdminFinance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMismatchOnly != widget.initialMismatchOnly) {
      setState(() => _mismatchOnly = widget.initialMismatchOnly);
    }
  }

  Future<void> load() async {
    final c = Supabase.instance.client;
    try {
      final results = await Future.wait([
        c
            .from('customer_fees_due')
            .select()
            .eq('status', 'open')
            .order('created_at', ascending: false),
        c
            .from('payment_flags')
            .select(
              'id,job_id,flag_type,details,resolved,created_at,'
              'job:jobs(id,final_amount,customer_declared_amount,mechanic_reported_cash,'
              'customer:profiles!jobs_customer_id_fkey(full_name,phone),'
              'mechanic:profiles!jobs_mechanic_id_fkey(full_name,phone))',
            )
            .eq('resolved', false)
            .order('created_at', ascending: false),
        c
            .from('payouts')
            .select()
            .order('created_at', ascending: false)
            .limit(50),
      ]);
      if (!mounted) return;
      setState(() {
        fees = results[0].map((e) => Map<String, dynamic>.from(e)).toList();
        flags = results[1].map((e) => Map<String, dynamic>.from(e)).toList();
        payouts = results[2].map((e) => Map<String, dynamic>.from(e)).toList();
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> rpc(String name, Map<String, dynamic> params) async {
    await Supabase.instance.client.rpc<dynamic>(name, params: params);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      currentRoute: _mismatchOnly ? '/mismatch' : '/finance',
      title: _mismatchOnly ? 'Cash mismatch review' : 'Payments & payouts',
      subtitle: _mismatchOnly
          ? 'Unresolved cash payment discrepancies'
          : 'Partner payouts, open customer fees, and cash mismatches',
      headerActions: SegmentedButton<bool>(
        segments: [
          const ButtonSegment(value: false, label: Text('Payments & payouts')),
          ButtonSegment(
            value: true,
            label: Text('Mismatches (${flags.length})'),
          ),
        ],
        selected: {_mismatchOnly},
        onSelectionChanged: (s) => setState(() => _mismatchOnly = s.first),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(StitchSpacing.xl),
                children: _mismatchOnly
                    ? _buildMismatchSection()
                    : [
                        ..._buildPayoutsSection(),
                        const SizedBox(height: StitchSpacing.xl),
                        ..._buildFeesSection(),
                      ],
              ),
            ),
    );
  }

  List<Widget> _buildMismatchSection() {
    if (flags.isEmpty) {
      return [
        const AdminCard(child: Text('No unresolved cash mismatches.')),
      ];
    }
    return [
      for (final f in flags) ...[
        Builder(
          builder: (context) {
            final job = f['job'] is Map
                ? Map<String, dynamic>.from(f['job'] as Map)
                : const <String, dynamic>{};
            final customer = job['customer'] is Map
                ? Map<String, dynamic>.from(job['customer'] as Map)
                : const <String, dynamic>{};
            final mechanic = job['mechanic'] is Map
                ? Map<String, dynamic>.from(job['mechanic'] as Map)
                : const <String, dynamic>{};

            return AdminCard(
              borderColor: StitchColors.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: StitchColors.warning,
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f['flag_type']?.toString() ?? 'Cash mismatch',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              'Job: ${f['job_id'] ?? '—'}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: () => rpc('admin_resolve_flag', {
                          'p_flag_id': f['id'],
                          'p_note': 'Reviewed by admin',
                        }),
                        child: const Text('Mark resolved'),
                      ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  Wrap(
                    spacing: StitchSpacing.lg,
                    runSpacing: StitchSpacing.xs,
                    children: [
                      Text(
                        'Customer declared: ${_formatRupees(job['customer_declared_amount'])}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        'Mechanic reported cash: ${_formatRupees(job['mechanic_reported_cash'])}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      if (job['final_amount'] != null)
                        Text(
                          'Job total: ${_formatRupees(job['final_amount'])}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Wrap(
                    spacing: StitchSpacing.sm,
                    runSpacing: StitchSpacing.xs,
                    children: [
                      _phoneChip(
                        context,
                        role: 'Customer',
                        name: customer['full_name']?.toString(),
                        phone: customer['phone']?.toString(),
                      ),
                      _phoneChip(
                        context,
                        role: 'Mechanic',
                        name: mechanic['full_name']?.toString(),
                        phone: mechanic['phone']?.toString(),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: StitchSpacing.sm),
      ],
    ];
  }

  List<Widget> _buildPayoutsSection() {
    return [
      Text('Partner payouts', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: StitchSpacing.sm),
      if (payouts.isEmpty)
        const AdminCard(child: Text('No payouts queued yet.'))
      else
        AdminCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < payouts.length; i++) ...[
                ListTile(
                  title: Text(
                    VLinkFormatters.inr(
                      (payouts[i]['amount'] as num?)?.toDouble() ?? 0,
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    payouts[i]['reference']?.toString() ??
                        'Payout #${payouts[i]['id'].toString().substring(0, 8)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminStatusBadge.forStatus(
                        payouts[i]['status']?.toString() ?? 'pending',
                      ),
                      const SizedBox(width: StitchSpacing.sm),
                      PopupMenuButton<String>(
                        onSelected: (s) {
                          if (s == 'approve') {
                            rpc('admin_approve_payout', {
                              'p_payout_id': payouts[i]['id'],
                            });
                          } else if (s == 'paid') {
                            rpc('admin_mark_payout_paid', {
                              'p_payout_id': payouts[i]['id'],
                              'p_reference': 'Manual payout',
                            });
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'approve',
                            child: Text('Approve payout'),
                          ),
                          PopupMenuItem(
                            value: 'paid',
                            child: Text('Mark paid'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (i < payouts.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
    ];
  }

  List<Widget> _buildFeesSection() {
    return [
      Text('Open customer fees', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: StitchSpacing.sm),
      if (fees.isEmpty)
        const AdminCard(child: Text('No open customer convenience fees.'))
      else
        AdminCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < fees.length; i++) ...[
                ListTile(
                  title: Text(
                    VLinkFormatters.inr(
                      (fees[i]['amount'] as num?)?.toDouble() ?? 0,
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    'Job: ${fees[i]['job_id'] ?? '—'}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  trailing: TextButton(
                    onPressed: () => rpc('admin_waive_fee', {
                      'p_fee_id': fees[i]['id'],
                      'p_note': 'Reviewed by admin',
                    }),
                    child: const Text('Waive fee'),
                  ),
                ),
                if (i < fees.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
    ];
  }

  String _formatRupees(dynamic raw) {
    if (raw == null) return 'Not reported';
    final num? parsed = raw is num ? raw : num.tryParse(raw.toString());
    if (parsed == null) return 'Not reported';
    return VLinkFormatters.inr(parsed.toDouble());
  }

  Widget _phoneChip(
    BuildContext context, {
    required String role,
    String? name,
    String? phone,
  }) {
    final cleanName = (name ?? '').trim();
    final cleanPhone = (phone ?? '').trim();
    final displayName = cleanName.isNotEmpty ? cleanName : role;
    if (cleanPhone.isEmpty) {
      return Chip(
        avatar: const Icon(Icons.person_outline, size: 16),
        label: Text('$role: $displayName · No phone'),
      );
    }
    return ActionChip(
      avatar: const Icon(Icons.phone_outlined, size: 16),
      label: Text('$role: $displayName · $cleanPhone'),
      onPressed: () => _callPhone(cleanPhone),
    );
  }

  Future<void> _callPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (!await launchUrl(uri)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open dialer for $phone')),
      );
    }
  }
}
