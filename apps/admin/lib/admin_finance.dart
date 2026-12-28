import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
            .select()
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
        AdminCard(
          borderColor: StitchColors.warning,
          child: Row(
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
}
