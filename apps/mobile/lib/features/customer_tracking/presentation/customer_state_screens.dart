import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';

/// Inspection Quote screen matching `CustomerInspectionQuote.html`.
class CustomerInspectionQuoteScreen extends ConsumerStatefulWidget {
  const CustomerInspectionQuoteScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<CustomerInspectionQuoteScreen> createState() =>
      _CustomerInspectionQuoteScreenState();
}

class _CustomerInspectionQuoteScreenState
    extends ConsumerState<CustomerInspectionQuoteScreen> {
  JobDetail? job;
  List<JobItem> items = const [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final repo = ref.read(requestRepositoryProvider);
    final client = ref.read(supabaseClientProvider);
    if (repo == null) return;
    final result = await repo.fetchJob(widget.jobId);
    List<JobItem> loadedItems = const [];
    if (client != null) {
      try {
        final rows = await client
            .from('job_items')
            .select()
            .eq('job_id', widget.jobId)
            .order('created_at', ascending: true);
        loadedItems = rows.map(JobItem.fromJson).toList(growable: false);
      } catch (_) {}
    }
    if (!mounted) return;
    result.when(
      ok: (value) => setState(() {
        job = value;
        items = loadedItems;
      }),
      err: (_) {},
    );
  }

  Future<void> _respond(bool approve, {double rejectFee = 0}) async {
    if (!approve) {
      final feeNote = rejectFee > 0
          ? 'Because the mechanic has arrived, rejecting this quote charges a travel convenience fee of ${VLinkFormatters.inr(rejectFee)}.'
          : 'Rejecting this quote will cancel the request.';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject quote?'),
          content: Text(feeNote),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep quote'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                rejectFee > 0
                    ? 'Reject (${VLinkFormatters.inr(rejectFee)} fee)'
                    : 'Reject quote',
              ),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    setState(() => busy = true);
    final result = await repo.respondQuote(widget.jobId, approve);
    if (!mounted) return;
    result.when(
      ok: (_) => context.pop(),
      err: (e) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeAppError(e, VLinkLocalizations.of(context))),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = job;
    if (current == null) {
      return const StitchScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final rejectFee = settings.waiveFeeOnQuoteReject
        ? 0.0
        : settings.estimateCancelFee(distanceKm: current.routeDistanceKm ?? 0);
    final total = items.isNotEmpty
        ? items.fold<double>(0, (sum, i) => sum + i.amount)
        : (current.agreedPrice ?? 0);

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Inspection quote',
        subtitle: current.pickupAddress ?? 'Pickup location',
        onBack: () => context.pop(),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchButton(
              label: busy
                  ? 'Approving...'
                  : 'Approve quote · ${VLinkFormatters.inr(total)}',
              icon: Icons.check_circle_outline,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: busy ? null : () => _respond(true),
            ),
            const SizedBox(height: StitchSpacing.sm),
            StitchButton(
              label: rejectFee > 0
                  ? 'Reject quote (${VLinkFormatters.inr(rejectFee)} fee)'
                  : 'Reject quote',
              icon: Icons.close,
              variant: StitchButtonVariant.dangerOutline,
              onPressed:
                  busy ? null : () => _respond(false, rejectFee: rejectFee),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          if (items.isNotEmpty) ...[
            StitchCard(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(StitchSpacing.lg),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Work & parts',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          '${items.length} items',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  for (var i = 0; i < items.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: StitchSpacing.lg,
                        vertical: StitchSpacing.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  items[i].description,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                                Text(
                                  '${items[i].kind} · Qty ${items[i].qty.toStringAsFixed(0)}',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            VLinkFormatters.inr(items[i].amount),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    if (i < items.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.lg),
          ],
          StitchCard(
            backgroundColor: StitchColors.primaryContainer,
            borderColor: StitchColors.onPrimary,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total estimate',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Pay only after repair is done',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  VLinkFormatters.inr(total),
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cancel With Fee screen matching `CancelWithFee.html`.
class CancelFeeScreen extends ConsumerStatefulWidget {
  const CancelFeeScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<CancelFeeScreen> createState() => _CancelFeeScreenState();
}

class _CancelFeeScreenState extends ConsumerState<CancelFeeScreen> {
  JobDetail? job;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    final result = await repo.fetchJob(widget.jobId);
    if (!mounted) return;
    result.when(
      ok: (value) => setState(() => job = value),
      err: (_) {},
    );
  }

  Future<void> _cancel() async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    setState(() => busy = true);
    final result = await repo.cancelJob(
      widget.jobId,
      reason: 'customer_cancelled_after_arrival',
    );
    if (!mounted) return;
    result.when(
      ok: (_) => context.pop(),
      err: (e) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeAppError(e, VLinkLocalizations.of(context))),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = job;
    if (current == null) {
      return const StitchScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final fee = settings.estimateCancelFee(
      distanceKm: current.routeDistanceKm ?? 0,
    );

    return StitchScaffold(
      backgroundColor: StitchColors.surfaceSubtle,
      body: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(StitchSpacing.xl),
            decoration: const BoxDecoration(
              color: StitchColors.card,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(StitchRadii.lg),
              ),
              border: Border(top: BorderSide(color: StitchColors.outline)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StitchStatusBadge(
                  label: 'Mechanic arrived',
                  icon: Icons.warning_amber_rounded,
                  backgroundColor: StitchColors.warningContainer,
                  foregroundColor: StitchColors.onWarningContainer,
                ),
                const SizedBox(height: StitchSpacing.md),
                Text(
                  'Cancel after arrival?',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: StitchSpacing.xs),
                Text(
                  'The mechanic has already reached your pickup pin.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchCard(
                  backgroundColor: StitchColors.surface,
                  borderColor: StitchColors.outlineVariant,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Travel convenience fee',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (current.routeDistanceKm != null)
                              Text(
                                '${current.routeDistanceKm!.toStringAsFixed(1)} km travelled to you',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                          ],
                        ),
                      ),
                      Text(
                        VLinkFormatters.inr(fee),
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchButton(
                  label: 'Keep request',
                  minHeight: StitchSizes.primaryButtonHeight,
                  onPressed: busy ? null : () => context.pop(),
                ),
                const SizedBox(height: StitchSpacing.sm),
                StitchButton(
                  label: busy
                      ? 'Cancelling...'
                      : 'Cancel and pay fee (${VLinkFormatters.inr(fee)})',
                  variant: StitchButtonVariant.dangerOutline,
                  onPressed: busy ? null : _cancel,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
