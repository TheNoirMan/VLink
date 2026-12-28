import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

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

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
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
          label: 'Submit feedback',
          icon: Icons.send_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: () => Navigator.pop(context),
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
