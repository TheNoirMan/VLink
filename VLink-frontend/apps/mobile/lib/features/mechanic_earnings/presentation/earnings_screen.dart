import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/data/mechanic_repository.dart';

/// Partner Earnings screen matching `Earnings.html`.
class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  double balance = 0;
  List<LedgerEntry> ledger = const [];
  List<PayoutRecord> payouts = const [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final repo = ref.read(mechanicRepositoryProvider);
    final id = ref.read(sessionControllerProvider).profile?.id;
    if (repo == null || id == null) return;
    final b = await repo.fetchBalance(id);
    final l = await repo.fetchLedger(id);
    final p = await repo.fetchPayouts(id);
    if (!mounted) return;
    setState(() {
      balance = b.when(ok: (v) => v, err: (_) => 0);
      ledger = l.when(ok: (v) => v, err: (_) => const []);
      payouts = p.when(ok: (v) => v, err: (_) => const []);
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final positive = balance >= 0;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Earnings',
        subtitle: 'Balance & payouts',
        trailing: StitchIconButton(
          icon: Icons.refresh_outlined,
          tooltip: 'Refresh earnings',
          size: StitchSizes.headerIconButton,
          onPressed: load,
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(StitchSpacing.pageMargin),
                children: [
                  StitchCard(
                    backgroundColor: positive
                        ? StitchColors.primaryContainer
                        : StitchColors.dangerContainer,
                    borderColor:
                        positive ? StitchColors.onPrimary : StitchColors.danger,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Net payable balance',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: StitchSpacing.xs),
                        Text(
                          VLinkFormatters.inr(balance),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: StitchSpacing.xs),
                        Text(
                          positive
                              ? 'VLink pays this after admin approval.'
                              : 'Commission owed to VLink. Dues may block new jobs.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: StitchSpacing.xl),
                  Text(
                    'Ledger',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  if (ledger.isEmpty)
                    const StitchCard(child: Text('No ledger entries yet.'))
                  else
                    StitchCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < ledger.length; i++) ...[
                            ListTile(
                              leading: Icon(
                                ledger[i].netAmount >= 0
                                    ? Icons.arrow_downward
                                    : Icons.arrow_upward,
                                color: ledger[i].netAmount >= 0
                                    ? StitchColors.success
                                    : StitchColors.danger,
                              ),
                              title: Text(ledger[i].entryType),
                              subtitle: Text(ledger[i].note ?? ''),
                              trailing: Text(
                                VLinkFormatters.inr(ledger[i].netAmount),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (i < ledger.length - 1) const Divider(height: 1),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: StitchSpacing.xl),
                  Text(
                    'Payout history',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  if (payouts.isEmpty)
                    const StitchCard(child: Text('No payouts yet.'))
                  else
                    for (final payout in payouts) ...[
                      StitchCard(
                        borderColor: payout.status == PayoutStatus.failed
                            ? StitchColors.danger
                            : StitchColors.outlineVariant,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    VLinkFormatters.inr(payout.amount),
                                    style:
                                        Theme.of(context).textTheme.titleLarge,
                                  ),
                                  if (payout.reference?.isNotEmpty == true)
                                    Text(
                                      'Ref: ${payout.reference!}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                ],
                              ),
                            ),
                            StitchStatusBadge(
                              label: payout.status.wireValue,
                              backgroundColor: payout.status == PayoutStatus.paid
                                  ? StitchColors.successContainer
                                  : payout.status == PayoutStatus.failed
                                      ? StitchColors.dangerContainer
                                      : StitchColors.warningContainer,
                              foregroundColor: payout.status == PayoutStatus.paid
                                  ? StitchColors.onSuccessContainer
                                  : payout.status == PayoutStatus.failed
                                      ? StitchColors.onDangerContainer
                                      : StitchColors.onWarningContainer,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: StitchSpacing.sm),
                    ],
                ],
              ),
            ),
    );
  }
}
