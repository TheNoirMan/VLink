import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_payment/data/payment_repository.dart';

enum _PayMethod { upi, cash }

/// Payment screen matching `stitch-screens/customer/payment/Payment.html`.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({required this.job, super.key});

  final JobDetail job;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  final _razorpay = Razorpay();
  late final TextEditingController _cashCtrl;
  List<JobItem> _items = const [];
  _PayMethod _method = _PayMethod.upi;
  bool _loading = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _cashCtrl = TextEditingController(
      text: (widget.job.finalAmount ?? 0).toStringAsFixed(0),
    );
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
    Future.microtask(_loadItems);
  }

  Future<void> _loadItems() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final rows = await client
          .from('job_items')
          .select()
          .eq('job_id', widget.job.id)
          .order('created_at', ascending: true);
      if (!mounted) return;
      setState(() => _items = rows.map(JobItem.fromJson).toList(growable: false));
    } catch (_) {}
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _razorpay.clear();
    super.dispose();
  }

  Future<void> _confirmPayment() async {
    if (_method == _PayMethod.upi) {
      await _startRazorpayPayment();
    } else {
      await _submitCashAmount();
    }
  }

  Future<void> _startRazorpayPayment() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final order =
          await PaymentRepository(client).createOrder(jobId: widget.job.id);
      _razorpay.open({
        'key': order.keyId,
        'amount': order.amountPaise,
        'currency': order.currency,
        'name': 'VLink',
        'description': 'Roadside assistance',
        'order_id': order.orderId,
        'retry': {'enabled': true, 'max_count': 2},
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Unable to start payment. Please try again.';
        });
      }
    }
  }

  Future<void> _submitCashAmount() async {
    final amount = double.tryParse(_cashCtrl.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _message = 'Enter the cash amount you paid.');
      return;
    }
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await PaymentRepository(client)
          .declareCash(jobId: widget.job.id, amount: amount);
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Cash amount submitted for mechanic confirmation.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Unable to confirm the cash amount. Please try again.';
        });
      }
    }
  }

  Future<void> _onSuccess(PaymentSuccessResponse response) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null ||
        response.orderId == null ||
        response.paymentId == null ||
        response.signature == null) {
      return;
    }
    setState(() {
      _loading = true;
      _message = 'Confirming your payment…';
    });
    try {
      await PaymentRepository(client).verifyPayment(
        orderId: response.orderId!,
        paymentId: response.paymentId!,
        signature: response.signature!,
      );
      if (mounted) {
        context.push('/review/${widget.job.id}');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Payment received; confirmation is pending.';
        });
      }
    }
  }

  void _onError(PaymentFailureResponse response) {
    if (mounted) {
      setState(() {
        _loading = false;
        _message = 'Payment was not completed. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.job.finalAmount ?? 0;
    final isPaid = widget.job.paymentStatus == PaymentStatus.paid;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Payment',
        onBack: () => context.pop(),
      ),
      bottomBar: isPaid
          ? Padding(
              padding: const EdgeInsets.all(StitchSpacing.pageMargin),
              child: StitchButton(
                label: 'Rate your mechanic',
                icon: Icons.star_outline,
                minHeight: StitchSizes.primaryButtonHeight,
                onPressed: () => context.push('/review/${widget.job.id}'),
              ),
            )
          : Container(
              decoration: const BoxDecoration(
                color: StitchColors.surface,
                border:
                    Border(top: BorderSide(color: StitchColors.outlineVariant)),
              ),
              padding: const EdgeInsets.all(StitchSpacing.pageMargin),
              child: StitchButton(
                label: _loading
                    ? 'Processing...'
                    : 'Confirm payment (${VLinkFormatters.inr(total)})',
                minHeight: StitchSizes.primaryButtonHeight,
                onPressed: _loading ? null : _confirmPayment,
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Service summary',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            widget.job.pickupAddress ?? 'Roadside assistance',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    StitchStatusBadge(
                      label: isPaid ? 'Paid' : 'Done',
                      backgroundColor: StitchColors.successContainer,
                      foregroundColor: StitchColors.onSuccessContainer,
                    ),
                  ],
                ),
                if (_items.isNotEmpty) ...[
                  const SizedBox(height: StitchSpacing.md),
                  const Divider(height: 1),
                  const SizedBox(height: StitchSpacing.sm),
                  for (final item in _items) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.description,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          VLinkFormatters.inr(item.amount),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: StitchSpacing.xs),
                  ],
                ],
                const Divider(height: StitchSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total payable',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      VLinkFormatters.inr(total),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.xl),
          if (!isPaid) ...[
            Text(
              'Choose payment method',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: StitchSpacing.sm),
            _PaymentMethodTile(
              icon: Icons.qr_code_2,
              title: 'UPI / Card (Razorpay)',
              subtitle: 'Instant server-confirmed payment',
              selected: _method == _PayMethod.upi,
              onTap: () => setState(() => _method = _PayMethod.upi),
            ),
            const SizedBox(height: StitchSpacing.sm),
            _PaymentMethodTile(
              icon: Icons.payments_outlined,
              title: 'Cash to mechanic',
              subtitle: 'Pay mechanic directly in cash',
              selected: _method == _PayMethod.cash,
              onTap: () => setState(() => _method = _PayMethod.cash),
            ),
            if (_method == _PayMethod.cash) ...[
              const SizedBox(height: StitchSpacing.md),
              StitchCard(
                backgroundColor: StitchColors.surface,
                child: StitchTextField(
                  label: 'Amount you paid (₹)',
                  controller: _cashCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  prefixIcon: Icons.currency_rupee,
                ),
              ),
            ],
          ],
          if (_message != null) ...[
            const SizedBox(height: StitchSpacing.lg),
            StitchCard(
              backgroundColor: StitchColors.primaryContainer,
              borderColor: StitchColors.outline,
              child: Text(_message!),
            ),
          ],
        ],
      ),
    );
  }
}

class _PaymentMethodTile extends StatelessWidget {
  const _PaymentMethodTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return StitchCard(
      backgroundColor:
          selected ? StitchColors.primaryContainer : StitchColors.card,
      borderColor: selected ? StitchColors.onPrimary : StitchColors.outline,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: StitchColors.onSurface),
          const SizedBox(width: StitchSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(subtitle, style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ),
          Icon(
            selected ? Icons.check_circle : Icons.radio_button_unchecked,
            color:
                selected ? StitchColors.onPrimary : StitchColors.onSurfaceMuted,
          ),
        ],
      ),
    );
  }
}
