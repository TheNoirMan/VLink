import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

enum _HistoryFilter { all, completed, cancelled }

/// History screen matching `History.html` and `PartnerHistory.html`.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  List<Map<String, dynamic>> rows = const [];
  bool loading = true;
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final result = await client
        .from('jobs')
        .select('id,status,payment_status,final_amount,pickup_address,created_at')
        .or('customer_id.eq.${user.id},mechanic_id.eq.${user.id}')
        .inFilter('status', const ['completed', 'paid', 'cancelled', 'expired'])
        .order('created_at', ascending: false)
        .limit(50);
    if (mounted) {
      setState(() {
        rows = result.map((e) => Map<String, dynamic>.from(e)).toList();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPartner = ref.watch(sessionControllerProvider).mechanic != null;
    final filtered = rows.where((r) {
      final st = r['status']?.toString() ?? '';
      return switch (_filter) {
        _HistoryFilter.all => true,
        _HistoryFilter.completed => st == 'completed' || st == 'paid',
        _HistoryFilter.cancelled => st == 'cancelled' || st == 'expired',
      };
    }).toList();

    return StitchScaffold(
      header: StitchStickyHeader(
        title: isPartner ? 'Job history' : 'Request history',
        subtitle: isPartner
            ? 'Your completed and cancelled jobs'
            : 'Your recent roadside assistance requests',
      ),
      body: Column(
        children: [
          if (isPartner)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                StitchSpacing.pageMargin,
                StitchSpacing.sm,
                StitchSpacing.pageMargin,
                StitchSpacing.xs,
              ),
              child: Row(
                children: [
                  StitchFilterChip(
                    label: 'All',
                    selected: _filter == _HistoryFilter.all,
                    onTap: () => setState(() => _filter = _HistoryFilter.all),
                  ),
                  const SizedBox(width: StitchSpacing.sm),
                  StitchFilterChip(
                    label: 'Completed',
                    selected: _filter == _HistoryFilter.completed,
                    onTap: () =>
                        setState(() => _filter = _HistoryFilter.completed),
                  ),
                  const SizedBox(width: StitchSpacing.sm),
                  StitchFilterChip(
                    label: 'Cancelled',
                    selected: _filter == _HistoryFilter.cancelled,
                    onTap: () =>
                        setState(() => _filter = _HistoryFilter.cancelled),
                  ),
                ],
              ),
            ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: load,
                    child: filtered.isEmpty
                        ? ListView(
                            padding:
                                const EdgeInsets.all(StitchSpacing.pageMargin),
                            children: [
                              const SizedBox(height: StitchSpacing.xxl),
                              StitchCard(
                                child: Column(
                                  children: [
                                    const Icon(
                                      Icons.history_outlined,
                                      size: 40,
                                      color: StitchColors.onSurfaceMuted,
                                    ),
                                    const SizedBox(height: StitchSpacing.md),
                                    Text(
                                      'No previous jobs yet',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: StitchSpacing.xs),
                                    Text(
                                      'Completed jobs and receipts will appear here.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding:
                                const EdgeInsets.all(StitchSpacing.pageMargin),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: StitchSpacing.sm),
                            itemBuilder: (_, i) {
                              final row = filtered[i];
                              final status = row['status']?.toString() ?? '';
                              final isCompleted =
                                  status == 'completed' || status == 'paid';
                              final isCancelled =
                                  status == 'cancelled' || status == 'expired';
                              final amount =
                                  (row['final_amount'] as num?)?.toDouble() ??
                                      0;
                              final createdRaw = row['created_at'] as String?;
                              final createdAt = createdRaw != null
                                  ? DateTime.tryParse(createdRaw)
                                  : null;
                              final address =
                                  (row['pickup_address'] as String?) ??
                                      'Roadside assistance';

                              return StitchCard(
                                onTap: () =>
                                    context.push('/job/${row['id']}/detail'),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        StitchStatusBadge(
                                          label: status,
                                          backgroundColor: isCompleted
                                              ? StitchColors.successContainer
                                              : isCancelled
                                                  ? StitchColors.dangerContainer
                                                  : StitchColors
                                                      .warningContainer,
                                          foregroundColor: isCompleted
                                              ? StitchColors.onSuccessContainer
                                              : isCancelled
                                                  ? StitchColors
                                                      .onDangerContainer
                                                  : StitchColors
                                                      .onWarningContainer,
                                        ),
                                        const Spacer(),
                                        Text(
                                          VLinkFormatters.inr(amount),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: StitchSpacing.sm),
                                    Text(
                                      address,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: StitchSpacing.xs),
                                    Text(
                                      '${createdAt != null ? VLinkFormatters.dateTimeIst(createdAt) : 'Recent'} · ${row['payment_status'] ?? 'pending'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
