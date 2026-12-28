import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

import 'admin_navigation.dart';

/// Support Inbox matching `stitch-screens/admin/admin-support/SupportInbox.html`.
class AdminSupport extends StatefulWidget {
  const AdminSupport({super.key});

  @override
  State<AdminSupport> createState() => _AdminSupportState();
}

class _AdminSupportState extends State<AdminSupport> {
  List<Map<String, dynamic>> rows = const [];
  Map<String, dynamic>? _selected;
  List<Map<String, dynamic>> _messages = const [];
  final TextEditingController _replyCtrl = TextEditingController();
  String _statusFilter = 'all';
  RealtimeChannel? channel;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    load();
    channel = Supabase.instance.client
        .channel('admin_support')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'support_tickets',
          callback: (_) => load(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    channel?.unsubscribe();
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final result = await Supabase.instance.client
        .from('support_tickets')
        .select(
          '*, requester:profiles!support_tickets_requester_id_fkey(full_name,phone,email), job:jobs(id,status,pickup_address,final_amount)',
        )
        .order('updated_at', ascending: false);
    if (!mounted) return;
    final list = result.map((e) => Map<String, dynamic>.from(e)).toList();
    setState(() {
      rows = list;
      _selected ??= list.isNotEmpty ? list.first : null;
    });
    if (_selected != null) {
      await _loadMessages(_selected!['id'].toString());
    }
  }

  Future<void> _loadMessages(String ticketId) async {
    final res = await Supabase.instance.client
        .from('support_messages')
        .select()
        .eq('ticket_id', ticketId)
        .order('created_at', ascending: true);
    if (mounted) {
      setState(
        () => _messages = res.map((e) => Map<String, dynamic>.from(e)).toList(),
      );
    }
  }

  Future<void> _sendReply() async {
    final ticket = _selected;
    final text = _replyCtrl.text.trim();
    if (ticket == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('support_messages').insert({
        'ticket_id': ticket['id'],
        'sender_id': Supabase.instance.client.auth.currentUser!.id,
        'body': text,
      });
      _replyCtrl.clear();
      await _loadMessages(ticket['id'].toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resolve(String id) async {
    await Supabase.instance.client
        .from('support_tickets')
        .update({'status': 'resolved'})
        .eq('id', id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _statusFilter == 'all'
        ? rows
        : rows.where((r) => r['status'] == _statusFilter).toList();

    return AdminShell(
      currentRoute: '/support',
      title: 'Support inbox',
      subtitle: 'Customer and mechanic support threads',
      headerActions: Wrap(
        spacing: StitchSpacing.sm,
        children: [
          for (final f in const ['all', 'open', 'replied', 'resolved'])
            ChoiceChip(
              label: Text(f.toUpperCase()),
              selected: _statusFilter == f,
              onSelected: (_) => setState(() => _statusFilter = f),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final threadList = ListView.separated(
            padding: const EdgeInsets.all(StitchSpacing.md),
            itemCount: filtered.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: StitchSpacing.sm),
            itemBuilder: (_, i) {
              final t = filtered[i];
              final req = t['requester'] as Map?;
              final selected = _selected?['id'] == t['id'];
              return AdminCard(
                backgroundColor:
                    selected ? StitchColors.primaryContainer : StitchColors.card,
                borderColor:
                    selected ? StitchColors.onPrimary : StitchColors.outlineVariant,
                onTap: () {
                  setState(() => _selected = t);
                  _loadMessages(t['id'].toString());
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            (req?['full_name'] as String?) ?? 'User',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        AdminStatusBadge.forStatus(
                          t['status']?.toString() ?? 'open',
                        ),
                      ],
                    ),
                    const SizedBox(height: StitchSpacing.xs),
                    Text(
                      '${_topicLabel(t['topic']?.toString())} · ${req?['phone'] ?? ''}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              );
            },
          );

          final chatPane = _selected == null
              ? const Center(child: Text('Select a support thread.'))
              : _buildChatPane(_selected!);

          if (!wide) {
            return Column(
              children: [
                SizedBox(height: 220, child: threadList),
                const Divider(height: 1),
                Expanded(child: chatPane),
              ],
            );
          }

          return Row(
            children: [
              SizedBox(width: 320, child: threadList),
              const VerticalDivider(width: 1),
              Expanded(child: chatPane),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChatPane(Map<String, dynamic> ticket) {
    final req = ticket['requester'] as Map?;
    final job = ticket['job'] as Map?;
    final uid = Supabase.instance.client.auth.currentUser?.id;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(StitchSpacing.lg),
          decoration: const BoxDecoration(
            color: StitchColors.card,
            border: Border(bottom: BorderSide(color: StitchColors.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (req?['full_name'] as String?) ?? 'User',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Topic: ${ticket['topic']} · ${job != null ? 'Job #${job['id'].toString().substring(0, 8)}' : 'General'}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              if (ticket['status'] != 'resolved')
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => _resolve(ticket['id'].toString()),
                  child: const Text('Mark resolved'),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(StitchSpacing.lg),
            children: [
              for (final m in _messages)
                Align(
                  alignment: m['sender_id'] == uid
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: StitchSpacing.sm),
                    child: AdminCard(
                      backgroundColor: m['sender_id'] == uid
                          ? StitchColors.primaryContainer
                          : StitchColors.card,
                      child: Text(m['body']?.toString() ?? ''),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(StitchSpacing.md),
          decoration: const BoxDecoration(
            color: StitchColors.card,
            border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replyCtrl,
                  onSubmitted: (_) => _sendReply(),
                  decoration: const InputDecoration(
                    hintText: 'Write a reply...',
                  ),
                ),
              ),
              const SizedBox(width: StitchSpacing.sm),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, StitchSizes.minButtonHeight),
                ),
                onPressed: _sending ? null : _sendReply,
                icon: const Icon(Icons.send, size: 18),
                label: const Text('Send'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _topicLabel(String? topic) {
    switch (topic) {
      case 'feedback':
        return 'Feedback';
      case 'safety':
        return 'Safety concern';
      case 'app_problem':
        return 'App problem';
      case 'payment':
        return 'Payment';
      case 'mechanic_customer':
        return 'Service / Mechanic';
      default:
        return 'Other';
    }
  }
}
