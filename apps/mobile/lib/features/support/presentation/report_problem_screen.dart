import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/support/data/support_repository.dart';

class ReportProblemScreen extends ConsumerStatefulWidget {
  const ReportProblemScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<ReportProblemScreen> createState() =>
      _ReportProblemScreenState();
}

class _ReportProblemScreenState extends ConsumerState<ReportProblemScreen> {
  String category = 'Service issue';
  final details = TextEditingController();
  bool submitting = false;

  @override
  void dispose() {
    details.dispose();
    super.dispose();
  }

  String _mapCategoryToTopic(String value) {
    switch (value) {
      case 'Payment issue':
        return 'payment';
      case 'Safety concern':
        return 'safety';
      case 'Service issue':
        return 'mechanic_customer';
      default:
        return 'other';
    }
  }

  Future<void> _submit() async {
    final text = details.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe what happened.')),
      );
      return;
    }
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    setState(() => submitting = true);
    try {
      await repo.createTicket(
        topic: _mapCategoryToTopic(category),
        jobId: widget.jobId,
        body: '[$category] $text',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report submitted. Our support team will reply soon.'),
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit report: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Report a problem',
        subtitle: 'Job #${widget.jobId.substring(0, 8)}',
        onBack: () => context.pop(),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: submitting ? 'Submitting...' : 'Submit report',
          icon: Icons.send_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: submitting ? null : _submit,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Problem type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'Service issue',
                      child: Text('Service issue'),
                    ),
                    DropdownMenuItem(
                      value: 'Payment issue',
                      child: Text('Payment issue'),
                    ),
                    DropdownMenuItem(
                      value: 'Safety concern',
                      child: Text('Safety concern'),
                    ),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (value) =>
                      setState(() => category = value ?? category),
                ),
                const SizedBox(height: StitchSpacing.md),
                TextField(
                  controller: details,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'What happened?',
                    hintText: 'Give us enough detail to investigate.',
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
