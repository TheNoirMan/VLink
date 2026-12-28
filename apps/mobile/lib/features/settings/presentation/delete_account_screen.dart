import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Delete Account screen matching `DeleteAccount.html`.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _checking = true;
  bool _deleting = false;
  String? _blockerTitle;
  String? _blockerSubtitle;
  String? _resolveRoute;

  @override
  void initState() {
    super.initState();
    Future.microtask(_checkBlockers);
  }

  Future<void> _checkBlockers() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _checking = false);
      return;
    }

    try {
      final results = await Future.wait([
        client
            .from('jobs')
            .select('id,status,payment_status')
            .or('customer_id.eq.$uid,mechanic_id.eq.$uid')
            .inFilter('status', const [
              'requested',
              'accepted',
              'en_route',
              'arrived',
              'inspecting',
              'quoted',
              'in_service',
            ])
            .limit(1),
        client
            .from('jobs')
            .select('id')
            .or('customer_id.eq.$uid,mechanic_id.eq.$uid')
            .eq('status', 'completed')
            .eq('payment_status', 'pending')
            .limit(1),
        client
            .from('customer_fees_due')
            .select('id,amount')
            .eq('customer_id', uid)
            .eq('status', 'open')
            .limit(1),
        client
            .from('payouts')
            .select('id,status')
            .eq('mechanic_id', uid)
            .inFilter('status', const ['pending', 'approved'])
            .limit(1),
      ]);

      String? title;
      String? subtitle;
      String? resolveRoute;

      final openJobs = results[0] as List;
      final unpaidJobs = results[1] as List;
      final openFees = results[2] as List;
      final openPayouts = results[3] as List;
      final isPartner = ref.read(sessionControllerProvider).mechanic != null;

      if (openJobs.isNotEmpty) {
        final j = openJobs.first as Map;
        final jid = j['id'].toString();
        title = 'Active job in progress';
        subtitle = 'Job #${jid.substring(0, 8)} · ${j['status']}';
        resolveRoute =
            isPartner ? '/mechanic/job/$jid' : '/customer/tracking/$jid';
      } else if (unpaidJobs.isNotEmpty) {
        final j = unpaidJobs.first as Map;
        final jid = j['id'].toString();
        title = 'Payment pending';
        subtitle = 'Job #${jid.substring(0, 8)} · Awaiting payment';
        resolveRoute = isPartner ? '/mechanic/job/$jid' : '/payment/$jid';
      } else if (openFees.isNotEmpty) {
        title = 'Open cancellation fee';
        subtitle = 'Settle your outstanding convenience fee first';
        resolveRoute = '/customer/pay-fee';
      } else if (openPayouts.isNotEmpty) {
        title = 'Payout in progress';
        subtitle = 'A partner payout is currently pending or approved';
        resolveRoute = '/mechanic/earnings';
      }

      if (!mounted) return;
      setState(() {
        _blockerTitle = title;
        _blockerSubtitle = subtitle;
        _resolveRoute = resolveRoute;
        _checking = false;
      });
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _deleteAccount() async {
    setState(() => _deleting = true);
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'delete-account',
      );
      if (res.status >= 400) {
        final data = res.data;
        final code = data is Map ? data['error']?.toString() : null;
        throw Exception(_errorMessage(code));
      }
      await ref.read(sessionControllerProvider.notifier).signOut();
      if (!mounted) return;
      context.go(AppRoutes.signIn);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error']?.toString() : null;
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorMessage(code ?? e.reasonPhrase))),
      );
      await _checkBlockers();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))),
      );
    }
  }

  String _errorMessage(String? code) {
    switch (code) {
      case 'open_job_or_payment_exists':
        return 'Account deletion is blocked while you have an open job, unpaid fee/balance, or pending payout.';
      case 'open_dispute_exists':
        return 'Account deletion is blocked while a payment dispute is still unresolved.';
      default:
        return code ?? 'Unable to delete account right now.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blockerTitle != null;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Delete account',
        onBack: () => context.pop(),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: blocked || _checking
            ? StitchButton(
                label: _checking ? 'Checking account...' : 'Delete my account',
                icon: Icons.lock_outline,
                variant: StitchButtonVariant.secondary,
                minHeight: StitchSizes.primaryButtonHeight,
                onPressed: null,
              )
            : StitchButton(
                label: _deleting ? 'Deleting account...' : 'Delete my account',
                icon: Icons.delete_forever_outlined,
                variant: StitchButtonVariant.danger,
                minHeight: StitchSizes.primaryButtonHeight,
                onPressed: _deleting ? null : _deleteAccount,
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          if (blocked) ...[
            Container(
              padding: const EdgeInsets.all(StitchSpacing.lg),
              decoration: BoxDecoration(
                color: StitchColors.warningContainer,
                borderRadius: BorderRadius.circular(StitchRadii.md),
                border: Border.all(color: StitchColors.warning),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: StitchColors.onWarningContainer,
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cannot delete account yet',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: StitchColors.onWarningContainer,
                                  ),
                            ),
                            const SizedBox(height: StitchSpacing.xs),
                            Text(
                              'You have an active job or pending payment. Please complete or settle it before deleting your account.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: StitchColors.onWarningContainer,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchCard(
                    padding: const EdgeInsets.all(StitchSpacing.md),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _blockerTitle!,
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              if (_blockerSubtitle != null)
                                Text(
                                  _blockerSubtitle!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        if (_resolveRoute != null)
                          TextButton(
                            onPressed: () => context.push(_resolveRoute!),
                            child: const Text('Resolve'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.lg),
          ],
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.delete_sweep_outlined,
                      color: StitchColors.danger,
                    ),
                    const SizedBox(width: StitchSpacing.sm),
                    Text(
                      'What is permanently deleted',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: StitchSpacing.md),
                const _BulletRow(
                  icon: Icons.close,
                  iconColor: StitchColors.danger,
                  text: 'Your profile, phone number, and sign-in credentials',
                ),
                const SizedBox(height: StitchSpacing.sm),
                const _BulletRow(
                  icon: Icons.close,
                  iconColor: StitchColors.danger,
                  text: 'Saved vehicles, workshop photos, and uploaded files',
                ),
                const SizedBox(height: StitchSpacing.sm),
                const _BulletRow(
                  icon: Icons.close,
                  iconColor: StitchColors.danger,
                  text: 'Saved pickup coordinates and chat history',
                ),
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.inventory_2_outlined,
                      color: StitchColors.onSurface,
                    ),
                    const SizedBox(width: StitchSpacing.sm),
                    Text(
                      'What must be kept',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: StitchSpacing.md),
                const _BulletRow(
                  icon: Icons.receipt_long_outlined,
                  iconColor: StitchColors.onSurfaceMuted,
                  text:
                      'Anonymised job invoices, payment records, and payout records for tax compliance',
                ),
                const SizedBox(height: StitchSpacing.sm),
                const _BulletRow(
                  icon: Icons.gavel_outlined,
                  iconColor: StitchColors.onSurfaceMuted,
                  text: 'Dispute and safety logs required by law',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({
    required this.icon,
    required this.iconColor,
    required this.text,
  });

  final IconData icon;
  final Color iconColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: StitchSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: StitchColors.onSurfaceMuted,
                ),
          ),
        ),
      ],
    );
  }
}
