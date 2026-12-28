import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/data/mechanic_repository.dart';

/// Partner Active Job screen matching `ActiveJob.html`, `InspectionQuote.html`,
/// `CompleteService.html`, and `CashReceived.html`.
class JobServiceScreen extends ConsumerStatefulWidget {
  const JobServiceScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<JobServiceScreen> createState() => _JobServiceScreenState();
}

class _JobServiceScreenState extends ConsumerState<JobServiceScreen> {
  JobDetail? job;
  bool busy = false;
  StreamSubscription<JobDetail>? sub;
  final description = TextEditingController();
  final price = TextEditingController();

  @override
  void dispose() {
    description.dispose();
    price.dispose();
    sub?.cancel();
    super.dispose();
  }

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
    result.when(
      ok: (value) {
        if (value != null) setState(() => job = value);
      },
      err: (_) {},
    );
    sub = repo.watchJob(widget.jobId).listen(
      (value) {
        if (mounted) setState(() => job = value);
      },
      onError: (_, _) {},
    );
  }

  Future<void> action(String name) async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    setState(() => busy = true);
    final result = switch (name) {
      'inspect' => await repo.startInspection(widget.jobId),
      'service' => await repo.beginService(widget.jobId),
      _ => await repo.completeJob(widget.jobId),
    };
    if (!mounted) return;
    result.when(
      ok: (value) => setState(() {
        job = value;
        busy = false;
      }),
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

  Future<void> submitQuote() async {
    final repo = ref.read(requestRepositoryProvider);
    final amount = double.tryParse(price.text.trim());
    if (repo == null ||
        description.text.trim().isEmpty ||
        amount == null ||
        amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a work description and valid amount.'),
        ),
      );
      return;
    }
    setState(() => busy = true);
    final result = await repo.submitQuote(widget.jobId, [
      {
        'kind': 'labour',
        'description': description.text.trim(),
        'qty': 1,
        'unit_price': amount,
      },
    ]);
    if (!mounted) return;
    result.when(
      ok: (value) {
        setState(() {
          job = value;
          busy = false;
        });
        description.clear();
        price.clear();
      },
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

  Future<void> confirmCash() async {
    final repo = ref.read(mechanicRepositoryProvider);
    final amount = double.tryParse(price.text.trim());
    if (repo == null || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the cash amount received.')),
      );
      return;
    }
    setState(() => busy = true);
    final result = await repo.confirmCash(jobId: widget.jobId, amount: amount);
    if (!mounted) return;
    result.when(
      ok: (_) => setState(() => busy = false),
      err: (error) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizeAppError(error, VLinkLocalizations.of(context)),
            ),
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

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Active job',
        subtitle:
            '${current.vehicleType.wireValue} · ${current.status.wireValue}',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchIconButton(
              icon: Icons.phone_outlined,
              tooltip: 'Call customer',
              size: StitchSizes.headerIconButton,
              onPressed: _callCustomer,
            ),
            const SizedBox(width: StitchSpacing.xs),
            StitchIconButton(
              icon: Icons.chat_bubble_outline,
              tooltip: 'Open chat',
              size: StitchSizes.headerIconButton,
              onPressed: () => context.push('/job/${widget.jobId}/chat'),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          if (current.pickup != null && EnvConfig.hasMapboxToken) ...[
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(StitchRadii.md),
                child: MapWidget(
                  styleUri: MapboxStyles.MAPBOX_STREETS,
                  viewport: CameraViewportState(
                    center: Point(
                      coordinates: Position(
                        current.pickup!.lng,
                        current.pickup!.lat,
                      ),
                    ),
                    zoom: 15,
                  ),
                  onMapCreated: (map) async {
                    await Future.wait([
                      map.scaleBar.updateSettings(
                        ScaleBarSettings(enabled: false),
                      ),
                      map.compass.updateSettings(
                        CompassSettings(enabled: false),
                      ),
                    ]);
                  },
                ),
              ),
            ),
            const SizedBox(height: StitchSpacing.md),
          ],
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StitchStatusBadge(label: current.status.wireValue),
                    const Spacer(),
                    if (current.agreedPrice != null)
                      Text(
                        VLinkFormatters.inr(current.agreedPrice!),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                  ],
                ),
                const SizedBox(height: StitchSpacing.sm),
                Text(
                  current.pickupAddress ?? 'Pickup location unavailable',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (current.pickupNote?.isNotEmpty == true) ...[
                  const SizedBox(height: StitchSpacing.xs),
                  Text(
                    current.pickupNote!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          if (current.status == JobStatus.accepted ||
              current.status == JobStatus.enRoute)
            StitchCard(
              backgroundColor: StitchColors.primaryContainer,
              borderColor: StitchColors.outline,
              child: Row(
                children: [
                  Icon(
                    current.status == JobStatus.accepted
                        ? Icons.hourglass_top_outlined
                        : Icons.navigation_outlined,
                    color: StitchColors.onPrimaryContainer,
                  ),
                  const SizedBox(width: StitchSpacing.md),
                  Expanded(
                    child: Text(
                      current.status == JobStatus.accepted
                          ? 'Waiting for the customer to confirm.'
                          : 'Navigate to the customer pickup pin.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: StitchColors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (current.status == JobStatus.arrived)
            StitchButton(
              label:
                  current.requiresQuote ? 'Start inspection' : 'Start service',
              icon: Icons.play_arrow_outlined,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: busy
                  ? null
                  : () => action(current.requiresQuote ? 'inspect' : 'service'),
            ),
          if (current.status == JobStatus.inspecting)
            StitchCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Inspection quote',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Work item',
                    controller: description,
                    hintText: 'Describe the repair',
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Amount (₹)',
                    controller: price,
                    hintText: '0',
                    keyboardType: TextInputType.number,
                    prefixIcon: Icons.currency_rupee,
                  ),
                  const SizedBox(height: StitchSpacing.lg),
                  StitchButton(
                    label: busy ? 'Sending...' : 'Send quote',
                    icon: Icons.send_outlined,
                    minHeight: StitchSizes.primaryButtonHeight,
                    onPressed: busy ? null : submitQuote,
                  ),
                ],
              ),
            ),
          if (current.status == JobStatus.inService)
            StitchButton(
              label: busy ? 'Completing...' : 'Complete job',
              icon: Icons.check_circle_outline,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: busy ? null : () => action('complete'),
            ),
          if (current.status == JobStatus.completed &&
              current.paymentStatus == PaymentStatus.pending)
            StitchCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Cash received',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: StitchSpacing.xs),
                  Text(
                    'Enter the cash amount collected from the customer.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Cash collected (₹)',
                    controller: price,
                    hintText: '0',
                    keyboardType: TextInputType.number,
                    prefixIcon: Icons.currency_rupee,
                  ),
                  const SizedBox(height: StitchSpacing.lg),
                  StitchButton(
                    label: busy ? 'Confirming...' : 'Confirm cash received',
                    icon: Icons.payments_outlined,
                    minHeight: StitchSizes.primaryButtonHeight,
                    onPressed: busy ? null : confirmCash,
                  ),
                ],
              ),
            ),
          if (current.status == JobStatus.completed &&
              current.paymentStatus == PaymentStatus.paid)
            StitchCard(
              backgroundColor: StitchColors.successContainer,
              borderColor: StitchColors.success,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Payment')),
                      StitchStatusBadge(
                        label: 'Paid',
                        backgroundColor: StitchColors.card,
                        foregroundColor: StitchColors.onSuccessContainer,
                      ),
                    ],
                  ),
                  const Divider(height: StitchSpacing.lg),
                  Row(
                    children: [
                      const Expanded(child: Text('Gross total')),
                      Text(
                        VLinkFormatters.inr(
                          current.finalAmount ?? current.agreedPrice ?? 0,
                        ),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _callCustomer() async {
    try {
      final res = await Supabase.instance.client.rpc<List<dynamic>>(
        'get_active_job_contact_phone',
        params: {'p_job_id': widget.jobId},
      );
      final first = res.isNotEmpty && res.first is Map
          ? Map<String, dynamic>.from(res.first as Map)
          : null;
      final phone = first?['phone']?.toString().trim() ?? '';
      if (phone.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Customer phone is unavailable for this job.'),
          ),
        );
        return;
      }
      final launched = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $phone')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to fetch customer phone: $e')),
      );
    }
  }
}
