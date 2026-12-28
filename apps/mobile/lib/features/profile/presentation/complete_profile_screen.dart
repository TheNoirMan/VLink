import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Complete/Edit Profile screen matching `EditProfile.html`.
class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  ConsumerState<CompleteProfileScreen> createState() =>
      _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends ConsumerState<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  bool _saving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(sessionControllerProvider).profile;
    _nameController = TextEditingController(text: profile?.fullName ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _submitError = null;
    });

    final result = await ref
        .read(sessionControllerProvider.notifier)
        .saveProfile(
          fullName: _nameController.text,
          phone: _phoneController.text,
        );

    if (!mounted) return;
    result.when(
      ok: (_) {
        setState(() => _saving = false);
        if (context.canPop()) context.pop();
      },
      err: (error) {
        final l10n = VLinkLocalizations.of(context);
        setState(() {
          _saving = false;
          _submitError = localizeAppError(error, l10n);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final profile = ref.watch(sessionControllerProvider).profile;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Edit profile',
        subtitle: 'Keep your contact details up to date',
        onBack: context.canPop() ? () => context.pop() : null,
        trailing: StitchIconButton(
          icon: Icons.logout,
          tooltip: l10n.signOut,
          size: StitchSizes.headerIconButton,
          onPressed: () =>
              ref.read(sessionControllerProvider.notifier).signOut(),
        ),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: _saving ? 'Saving...' : l10n.saveAndContinue,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: _saving ? null : _submit,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StitchCard(
                child: Row(
                  children: [
                    VAvatar(
                      name: _nameController.text.isNotEmpty
                          ? _nameController.text
                          : (profile?.fullName ?? 'VLink'),
                      size: 56,
                      verified: true,
                    ),
                    const SizedBox(width: StitchSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile?.email ?? 'Account email',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: StitchSpacing.xs),
                          Text(
                            l10n.completeProfileSubtitle,
                            style: Theme.of(context).textTheme.labelSmall,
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
                    StitchTextField(
                      label: l10n.fullNameLabel,
                      controller: _nameController,
                      hintText: l10n.fullNameHint,
                      validator: (val) => VLinkValidators.isValidName(val)
                          ? null
                          : l10n.fullNameRequired,
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    StitchTextField(
                      label: l10n.phoneLabel,
                      controller: _phoneController,
                      hintText: l10n.phoneHint,
                      keyboardType: TextInputType.phone,
                      prefixIcon: Icons.call_outlined,
                      validator: (val) =>
                          VLinkValidators.isValidIndianPhone(val)
                              ? null
                              : l10n.phoneInvalid,
                    ),
                  ],
                ),
              ),
              if (_submitError != null) ...[
                const SizedBox(height: StitchSpacing.lg),
                StitchCard(
                  backgroundColor: StitchColors.dangerContainer,
                  borderColor: StitchColors.danger,
                  child: Text(
                    _submitError!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: StitchColors.onDangerContainer,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
