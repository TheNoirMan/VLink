import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Payment success & review screen matching `PaymentSuccess.html`.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  int rating = 5;
  final comment = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || busy) return;
    setState(() => busy = true);
    try {
      await client.rpc<dynamic>(
        'submit_review',
        params: {
          'p_job_id': widget.jobId,
          'p_rating': rating,
          'p_comment':
              comment.text.trim().isEmpty ? null : comment.text.trim(),
        },
      );
      if (mounted) context.go(AppRoutes.customer);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review could not be submitted.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: const StitchStickyHeader(title: 'Payment successful'),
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
              label: busy ? 'Submitting...' : 'Submit review',
              icon: Icons.check_circle_outline,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: busy ? null : submit,
            ),
            const SizedBox(height: StitchSpacing.xs),
            TextButton(
              onPressed: busy ? null : () => context.go(AppRoutes.customer),
              child: const Text('Skip for now'),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            backgroundColor: StitchColors.successContainer,
            borderColor: StitchColors.success,
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  color: StitchColors.onSuccessContainer,
                  size: 32,
                ),
                const SizedBox(width: StitchSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Payment successful',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: StitchColors.onSuccessContainer,
                        ),
                      ),
                      Text(
                        'Receipt #${widget.jobId.substring(0, 8)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: StitchColors.onSuccessContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchCard(
            child: Column(
              children: [
                Text(
                  'Rate your mechanic',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: StitchSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      tooltip: '${i + 1} star${i == 0 ? '' : 's'}',
                      onPressed: () => setState(() => rating = i + 1),
                      icon: Icon(
                        i < rating ? Icons.star : Icons.star_border,
                        size: 36,
                        color: i < rating
                            ? StitchColors.warning
                            : StitchColors.outline,
                      ),
                    ),
                  ),
                ),
                Text(
                  '$rating out of 5',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: StitchSpacing.lg),
                TextField(
                  controller: comment,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Share how the repair went (optional)',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
