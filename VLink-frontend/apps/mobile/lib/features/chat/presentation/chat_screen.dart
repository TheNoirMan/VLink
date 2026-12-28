import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Job chat screen matching `MechanicChat.html`.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final input = TextEditingController();
  final messages = <ChatMessage>[];
  RealtimeChannel? channel;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    final rows = await client
        .from('messages')
        .select()
        .eq('job_id', widget.jobId)
        .order('created_at');
    if (!mounted) return;
    setState(() => messages.addAll(rows.map(ChatMessage.fromJson)));
    await client.rpc<dynamic>(
      'mark_messages_read',
      params: {'p_job_id': widget.jobId},
    );
    channel = client
        .channel('chat_${widget.jobId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'job_id',
            value: widget.jobId,
          ),
          callback: (payload) {
            if (mounted) {
              setState(
                () => messages.add(ChatMessage.fromJson(payload.newRecord)),
              );
            }
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    channel?.unsubscribe();
    input.dispose();
    super.dispose();
  }

  Future<void> send([String? quickText]) async {
    final text = (quickText ?? input.text).trim();
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (text.isEmpty || client == null || user == null || sending) return;
    setState(() => sending = true);
    try {
      await client.from('messages').insert({
        'job_id': widget.jobId,
        'sender_id': user.id,
        'body': text,
      });
      if (quickText == null) input.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message could not be sent.')),
        );
      }
    }
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.read(supabaseClientProvider)?.auth.currentUser?.id;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Job chat',
        subtitle: 'Job #${widget.jobId.substring(0, 8)}',
        onBack: () => context.pop(),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ActionChip(
                    label: const Text('Call on arrival'),
                    onPressed: () => send('Call on arrival'),
                  ),
                  const SizedBox(width: StitchSpacing.sm),
                  ActionChip(
                    label: const Text('Sharing landmark'),
                    onPressed: () => send('Near main road landmark'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => send(),
                    decoration: const InputDecoration(
                      hintText: 'Write a message...',
                    ),
                  ),
                ),
                const SizedBox(width: StitchSpacing.sm),
                StitchIconButton(
                  icon: Icons.send,
                  tooltip: 'Send message',
                  backgroundColor: StitchColors.primary,
                  onPressed: sending ? () {} : () => send(),
                ),
              ],
            ),
          ],
        ),
      ),
      body: messages.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(StitchSpacing.pageMargin),
                child: StitchCard(
                  child: Text(
                    'Send a message to coordinate your roadside assistance.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(StitchSpacing.pageMargin),
              itemCount: messages.length,
              itemBuilder: (_, i) {
                final mine = messages[i].senderId == currentUser;
                return Align(
                  alignment:
                      mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 300),
                    margin: const EdgeInsets.only(bottom: StitchSpacing.sm),
                    padding: const EdgeInsets.symmetric(
                      horizontal: StitchSpacing.md,
                      vertical: StitchSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: mine
                          ? StitchColors.primaryContainer
                          : StitchColors.card,
                      borderRadius: BorderRadius.circular(StitchRadii.md),
                      border: Border.all(
                        color: mine
                            ? StitchColors.onPrimary
                            : StitchColors.outlineVariant,
                      ),
                    ),
                    child: Text(
                      messages[i].body,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: StitchColors.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
