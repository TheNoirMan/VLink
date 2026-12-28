import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({super.key, required this.jobId});

  final String jobId;

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  String category = 'Service issue';
  final details = TextEditingController();

  @override
  void dispose() {
    details.dispose();
    super.dispose();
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
          label: 'Submit report',
          icon: Icons.send_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: () => Navigator.pop(context),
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
