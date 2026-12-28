import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/support/data/support_repository.dart';

/// Support screen matching `SupportChat.html` & `PartnerSupportChat.html`.
class SupportTicketsScreen extends ConsumerStatefulWidget {
  const SupportTicketsScreen({super.key});

  @override
  ConsumerState<SupportTicketsScreen> createState() =>
      _SupportTicketsScreenState();
}

class _SupportTicketsScreenState extends ConsumerState<SupportTicketsScreen> {
  final body = TextEditingController();
  String topic = 'app_problem';
  bool sending = false;
  List<Map<String, dynamic>> tickets = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    try {
      final rows = await repo.tickets();
      if (mounted) setState(() => tickets = rows);
    } catch (_) {}
  }

  Future<void> _send() async {
    if (body.text.trim().isEmpty || sending) return;
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    setState(() => sending = true);
    try {
      await repo.createTicket(topic: topic, body: body.text.trim());
      body.clear();
      await _load();
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Help & support',
        subtitle: 'VLink Support Desk',
        onBack: () => context.pop(),
        trailing: StitchIconButton(
          icon: Icons.call_outlined,
          tooltip: 'Call support',
          size: StitchSizes.headerIconButton,
          onPressed: () => launchUrl(Uri.parse('tel:+919840122334')),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Topic',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: StitchSpacing.xs),
                Wrap(
                  spacing: StitchSpacing.sm,
                  runSpacing: StitchSpacing.sm,
                  children: [
                    for (final item in const [
                      ('payment', 'Payment'),
                      ('mechanic_customer', 'Mechanic / Customer'),
                      ('app_problem', 'App problem'),
                      ('other', 'Other'),
                    ])
                      StitchFilterChip(
                        label: item.$2,
                        selected: topic == item.$1,
                        onTap: () => setState(() => topic = item.$1),
                      ),
                  ],
                ),
                const SizedBox(height: StitchSpacing.md),
                TextField(
                  controller: body,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Message',
                    hintText: 'Tell us what happened.',
                  ),
                ),
                const SizedBox(height: StitchSpacing.md),
                StitchButton(
                  label: sending ? 'Sending...' : 'Send to support',
                  icon: Icons.send_outlined,
                  onPressed: sending ? null : _send,
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.xl),
          Text(
            'Your tickets',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: StitchSpacing.sm),
          if (tickets.isEmpty)
            const StitchCard(child: Text('No support tickets yet.'))
          else
            for (final ticket in tickets) ...[
              StitchCard(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SupportTicketDetailScreen(ticket: ticket),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.support_agent_outlined),
                    const SizedBox(width: StitchSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ticket['topic'].toString(),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            'Status: ${ticket['status']}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.sm),
            ],
        ],
      ),
    );
  }
}

class SupportTicketDetailScreen extends ConsumerStatefulWidget {
  const SupportTicketDetailScreen({required this.ticket, super.key});

  final Map<String, dynamic> ticket;

  @override
  ConsumerState<SupportTicketDetailScreen> createState() =>
      _SupportTicketDetailScreenState();
}

class _SupportTicketDetailScreenState
    extends ConsumerState<SupportTicketDetailScreen> {
  final input = TextEditingController();
  List<Map<String, dynamic>> messages = const [];
  bool sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    final rows = await repo.messages(widget.ticket['id'].toString());
    if (mounted) setState(() => messages = rows);
  }

  Future<void> _send() async {
    if (input.text.trim().isEmpty) return;
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    setState(() => sending = true);
    try {
      await repo.send(widget.ticket['id'].toString(), input.text.trim());
      input.clear();
      await _load();
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _reopen() async {
    final repo = ref.read(supportRepositoryProvider);
    if (repo == null) return;
    await repo.reopen(widget.ticket['id'].toString());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Support ticket',
        subtitle: widget.ticket['topic'].toString(),
        onBack: () => Navigator.pop(context),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                decoration: const InputDecoration(hintText: 'Reply...'),
              ),
            ),
            const SizedBox(width: StitchSpacing.sm),
            StitchIconButton(
              icon: Icons.send,
              tooltip: 'Send reply',
              backgroundColor: StitchColors.primary,
              onPressed: sending ? () {} : _send,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          for (final message in messages)
            Align(
              alignment: message['sender_id'] == uid
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: StitchSpacing.sm),
                child: StitchCard(
                  backgroundColor: message['sender_id'] == uid
                      ? StitchColors.primaryContainer
                      : StitchColors.card,
                  child: Text(message['body'].toString()),
                ),
              ),
            ),
          if (widget.ticket['status'] == 'resolved') ...[
            const SizedBox(height: StitchSpacing.md),
            StitchButton(
              label: 'Reopen ticket',
              icon: Icons.refresh,
              variant: StitchButtonVariant.secondary,
              onPressed: _reopen,
            ),
          ],
        ],
      ),
    );
  }
}
