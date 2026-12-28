import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';

final supportRepositoryProvider = Provider<SupportRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupportRepository(client);
});

class SupportRepository {
  SupportRepository(this.client);
  final SupabaseClient client;

  Future<List<Map<String, dynamic>>> tickets() async => (await client.from('support_tickets').select().order('updated_at', ascending: false)).map((e) => Map<String, dynamic>.from(e)).toList();
  Future<List<Map<String, dynamic>>> messages(String ticketId) async => (await client.from('support_messages').select().eq('ticket_id', ticketId).order('created_at')).map((e) => Map<String, dynamic>.from(e)).toList();
  Future<String> createTicket({required String topic, String? jobId, required String body}) async {
    final user = client.auth.currentUser!;
    final ticket = await client.from('support_tickets').insert({'requester_id': user.id, 'topic': topic, 'job_id': jobId}).select('id').single();
    await client.from('support_messages').insert({'ticket_id': ticket['id'], 'sender_id': user.id, 'body': body});
    return ticket['id'].toString();
  }
  Future<void> send(String ticketId, String body) async => client.from('support_messages').insert({'ticket_id': ticketId, 'sender_id': client.auth.currentUser!.id, 'body': body});
  Future<void> reopen(String ticketId) async => client.from('support_tickets').update({'status': 'open'}).eq('id', ticketId).eq('requester_id', client.auth.currentUser!.id);
  RealtimeChannel watch(void Function() refresh) => client.channel('support_user_${client.auth.currentUser!.id}').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'support_tickets', callback: (_) => refresh()).subscribe();
}
