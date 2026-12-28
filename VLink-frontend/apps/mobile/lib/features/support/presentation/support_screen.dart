import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/support/data/support_repository.dart';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Help & support',
        subtitle: 'Frequently asked questions',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final item in const [
                  (
                    'How do I track my mechanic?',
                    'Open the active job from Home. The map shows the mechanic, route, ETA, and chat action.',
                  ),
                  (
                    'When can I cancel for free?',
                    'Cancellation is free before GPS-verified mechanic arrival.',
                  ),
                  (
                    'How are payments confirmed?',
                    'Online and cash payments are confirmed by the server.',
                  ),
                ]) ...[
                  ExpansionTile(
                    title: Text(
                      item.$1,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      StitchSpacing.lg,
                      0,
                      StitchSpacing.lg,
                      StitchSpacing.lg,
                    ),
                    children: [Text(item.$2)],
                  ),
                  const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchButton(
            label: 'Send feedback',
            icon: Icons.rate_review_outlined,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FeedbackScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final controller = TextEditingController();
  bool submitting = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = controller.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your feedback.')),
      );
      return;
    }
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    setState(() => submitting = true);
    try {
      await repo.createTicket(topic: 'feedback', body: text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you for your feedback!')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit feedback: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Feedback',
        onBack: () => Navigator.pop(context),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: submitting ? 'Submitting...' : 'Submit feedback',
          icon: Icons.send_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: submitting ? null : _submit,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchCard(
          child: TextField(
            controller: controller,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Your feedback',
              hintText: 'Tell us what would make this experience better.',
            ),
          ),
        ),
      ),
    );
  }
}
