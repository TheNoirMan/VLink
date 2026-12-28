import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_payment/data/payment_repository.dart';

/// Allows a customer to pay an open cancellation / quote-rejection fee via Razorpay
/// and immediately unblock new roadside requests.
class PayFeeScreen extends ConsumerStatefulWidget {
  const PayFeeScreen({required this.fee, super.key});

  final OpenFeeDue fee;

  @override
  ConsumerState<PayFeeScreen> createState() => _PayFeeScreenState();
}

class _PayFeeScreenState extends ConsumerState<PayFeeScreen> {
  final _razorpay = Razorpay();
  bool _loading = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  Future<void> _startPayment() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || _loading) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final order = await PaymentRepository(client)
          .createFeeOrder(feeDueId: widget.fee.id);
      _razorpay.open({
        'key': order.keyId,
        'amount': order.amountPaise,
        'currency': order.currency,
        'name': 'VLink',
        'description': 'Travel convenience fee',
        'order_id': order.orderId,
        'retry': {'enabled': true, 'max_count': 2},
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Unable to start fee payment. Please try again.';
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
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Incomplete payment response. Please try again.';
        });
      }
      return;
    }
    try {
      await PaymentRepository(client).verifyPayment(
        orderId: response.orderId!,
        paymentId: response.paymentId!,
        signature: response.signature!,
      );
      await ref.read(sessionControllerProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fee paid. You can request help again.')),
      );
      context.pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Payment verification failed. Please contact support.';
        });
      }
    }
  }

  void _onError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _message = response.message ?? 'Payment was cancelled or failed.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Pay convenience fee',
        onBack: () => context.pop(),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: _loading
              ? 'Processing...'
              : 'Pay ${VLinkFormatters.inr(widget.fee.amount)}',
          icon: Icons.payments_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: _loading ? null : _startPayment,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StitchCard(
              backgroundColor: StitchColors.warningContainer,
              borderColor: StitchColors.warning,
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: StitchColors.onWarningContainer,
                  ),
                  const SizedBox(width: StitchSpacing.md),
                  Expanded(
                    child: Text(
                      'Settle this travel convenience fee to unblock new roadside requests.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: StitchColors.onWarningContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.lg),
            StitchCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Amount due',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    VLinkFormatters.inr(widget.fee.amount),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ],
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: StitchSpacing.lg),
              StitchCard(
                backgroundColor: StitchColors.dangerContainer,
                borderColor: StitchColors.danger,
                child: Text(
                  _message!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: StitchColors.onDangerContainer,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
