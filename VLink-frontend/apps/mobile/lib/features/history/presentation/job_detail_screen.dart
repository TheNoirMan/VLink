import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';

class JobDetailScreen extends ConsumerStatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends ConsumerState<JobDetailScreen> {
  JobDetail? job;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    final result = await repo.fetchJob(widget.jobId);
    if (!mounted) return;
    result.when(ok: (value) => setState(() => job = value), err: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final current = job;
    if (current == null) {
      return const StitchScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isDone = current.status == JobStatus.completed ||
        current.status == JobStatus.paid;
    final isCancelled = current.status == JobStatus.cancelled ||
        current.status == JobStatus.expired;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Service receipt',
        subtitle: 'Job #${current.id.substring(0, 8)}',
        onBack: () => context.pop(),
        trailing: StitchIconButton(
          icon: Icons.refresh_outlined,
          tooltip: 'Refresh',
          size: StitchSizes.headerIconButton,
          onPressed: load,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StitchStatusBadge(
                      label: current.status.wireValue,
                      backgroundColor: isDone
                          ? StitchColors.successContainer
                          : isCancelled
                              ? StitchColors.dangerContainer
                              : StitchColors.primaryContainer,
                      foregroundColor: isDone
                          ? StitchColors.onSuccessContainer
                          : isCancelled
                              ? StitchColors.onDangerContainer
                              : StitchColors.onPrimaryContainer,
                    ),
                    const Spacer(),
                    if (current.createdAt != null)
                      Text(
                        VLinkFormatters.dateTimeIst(current.createdAt!),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
                const SizedBox(height: StitchSpacing.md),
                Text(
                  current.pickupAddress ?? 'Pickup location not available',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          Text('Payment', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('Payment status')),
                    StitchStatusBadge(
                      label: current.paymentStatus.wireValue,
                      backgroundColor:
                          current.paymentStatus == PaymentStatus.paid
                              ? StitchColors.successContainer
                              : StitchColors.warningContainer,
                      foregroundColor:
                          current.paymentStatus == PaymentStatus.paid
                              ? StitchColors.onSuccessContainer
                              : StitchColors.onWarningContainer,
                    ),
                  ],
                ),
                const Divider(height: StitchSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      VLinkFormatters.inr(
                        current.finalAmount ?? current.agreedPrice ?? 0,
                      ),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (current.paymentStatus == PaymentStatus.paid) ...[
            const SizedBox(height: StitchSpacing.lg),
            StitchButton(
              label: 'Rate service',
              icon: Icons.star_outline,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: () => context.push('/review/${current.id}'),
            ),
          ],
          const SizedBox(height: StitchSpacing.sm),
          StitchButton(
            label: 'Report a problem',
            icon: Icons.flag_outlined,
            variant: StitchButtonVariant.secondary,
            onPressed: () => context.push('/job/${current.id}/report'),
          ),
        ],
      ),
    );
  }
}
