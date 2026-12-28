import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/vehicles/data/vehicle_repository.dart';

/// Vehicles CRUD screen styled with Stitch tokens.
class VehiclesScreen extends ConsumerStatefulWidget {
  const VehiclesScreen({super.key, this.onVehicleSelected});

  final ValueChanged<Vehicle>? onVehicleSelected;

  @override
  ConsumerState<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends ConsumerState<VehiclesScreen> {
  Future<void> _openEditor([Vehicle? existing]) async {
    final saved = await showModalBottomSheet<Vehicle>(
      context: context,
      isScrollControlled: true,
      backgroundColor: StitchColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StitchRadii.lg),
        ),
      ),
      builder: (ctx) => _VehicleEditorSheet(existing: existing),
    );
    if (saved != null) {
      ref.invalidate(myVehiclesProvider);
      if (widget.onVehicleSelected != null && mounted) {
        widget.onVehicleSelected!(saved);
      }
    }
  }

  Future<void> _deleteVehicle(Vehicle vehicle) async {
    final l10n = VLinkLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteVehicle),
        content: Text(l10n.deleteVehicleConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repo = ref.read(vehicleRepositoryProvider);
    if (repo == null) return;
    final res = await repo.deleteVehicle(vehicle.id);
    if (!mounted) return;
    res.when(
      ok: (_) => ref.invalidate(myVehiclesProvider),
      err: (err) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(localizeAppError(err, l10n))));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final vehiclesAsync = ref.watch(myVehiclesProvider);

    return StitchScaffold(
      header: StitchStickyHeader(
        title: l10n.vehiclesTitle,
        subtitle: 'Choose or manage your saved vehicles',
        onBack: () => context.pop(),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: l10n.addVehicle,
          icon: Icons.add,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: () => _openEditor(),
        ),
      ),
      body: vehiclesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(StitchSpacing.pageMargin),
            child: StitchCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(localizeAppError(AppError.fromException(err), l10n)),
                  const SizedBox(height: StitchSpacing.md),
                  StitchButton(
                    label: 'Retry',
                    onPressed: () => ref.invalidate(myVehiclesProvider),
                  ),
                ],
              ),
            ),
          ),
        ),
        data: (vehicles) {
          if (vehicles.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(StitchSpacing.pageMargin),
                child: StitchCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.directions_car_outlined,
                        size: 40,
                        color: StitchColors.onSurfaceMuted,
                      ),
                      const SizedBox(height: StitchSpacing.md),
                      Text(
                        l10n.noVehiclesTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: StitchSpacing.xs),
                      Text(
                        l10n.noVehiclesSubtitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(StitchSpacing.pageMargin),
            itemCount: vehicles.length,
            separatorBuilder: (_, _) => const SizedBox(height: StitchSpacing.sm),
            itemBuilder: (context, index) {
              final v = vehicles[index];
              return StitchCard(
                onTap: widget.onVehicleSelected != null
                    ? () => widget.onVehicleSelected!(v)
                    : () => _openEditor(v),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: StitchColors.primaryContainer,
                        borderRadius: BorderRadius.circular(StitchRadii.md),
                      ),
                      child: Icon(
                        v.type == VehicleType.bike
                            ? Icons.two_wheeler
                            : Icons.directions_car,
                        color: StitchColors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: StitchSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.displayLabel,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            v.type == VehicleType.bike
                                ? l10n.vehicleBike
                                : l10n.vehicleCar,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') _openEditor(v);
                        if (action == 'delete') _deleteVehicle(v);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(l10n.editVehicle),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(l10n.deleteVehicle),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _VehicleEditorSheet extends ConsumerStatefulWidget {
  const _VehicleEditorSheet({this.existing});

  final Vehicle? existing;

  @override
  ConsumerState<_VehicleEditorSheet> createState() =>
      _VehicleEditorSheetState();
}

class _VehicleEditorSheetState extends ConsumerState<_VehicleEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late VehicleType _type;
  late final TextEditingController _makeCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _regCtrl;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _type = widget.existing?.type ?? VehicleType.bike;
    _makeCtrl = TextEditingController(text: widget.existing?.make ?? '');
    _modelCtrl = TextEditingController(text: widget.existing?.model ?? '');
    _regCtrl = TextEditingController(text: widget.existing?.regNumber ?? '');
  }

  @override
  void dispose() {
    _makeCtrl.dispose();
    _modelCtrl.dispose();
    _regCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final repo = ref.read(vehicleRepositoryProvider);
    final userId = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    if (repo == null || userId == null) return;

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final Result<Vehicle> res;
    if (widget.existing == null) {
      res = await repo.createVehicle(
        ownerId: userId,
        type: _type,
        make: _makeCtrl.text,
        model: _modelCtrl.text,
        regNumber: _regCtrl.text,
      );
    } else {
      res = await repo.updateVehicle(
        id: widget.existing!.id,
        type: _type,
        make: _makeCtrl.text,
        model: _modelCtrl.text,
        regNumber: _regCtrl.text,
      );
    }

    if (!mounted) return;
    res.when(
      ok: (v) => Navigator.of(context).pop(v),
      err: (err) {
        final l10n = VLinkLocalizations.of(context);
        setState(() {
          _saving = false;
          _errorText = localizeAppError(err, l10n);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        StitchSpacing.xl,
        StitchSpacing.xl,
        StitchSpacing.xl,
        StitchSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null ? l10n.addVehicle : l10n.editVehicle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: StitchSpacing.lg),
              SegmentedButton<VehicleType>(
                segments: [
                  ButtonSegment(
                    value: VehicleType.bike,
                    icon: const Icon(Icons.two_wheeler),
                    label: Text(l10n.vehicleBike),
                  ),
                  ButtonSegment(
                    value: VehicleType.car,
                    icon: const Icon(Icons.directions_car),
                    label: Text(l10n.vehicleCar),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (sel) => setState(() => _type = sel.first),
              ),
              const SizedBox(height: StitchSpacing.md),
              StitchTextField(
                label: l10n.makeLabel,
                controller: _makeCtrl,
                hintText: l10n.makeHint,
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? l10n.makeHint : null,
              ),
              const SizedBox(height: StitchSpacing.md),
              StitchTextField(
                label: l10n.modelLabel,
                controller: _modelCtrl,
                hintText: l10n.modelHint,
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? l10n.modelHint : null,
              ),
              const SizedBox(height: StitchSpacing.md),
              StitchTextField(
                label: l10n.regNumberLabel,
                controller: _regCtrl,
                hintText: l10n.regNumberHint,
                validator: (v) =>
                    (v?.trim().length ?? 0) < 4 ? l10n.regNumberHint : null,
              ),
              if (_errorText != null) ...[
                const SizedBox(height: StitchSpacing.md),
                Text(
                  _errorText!,
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: StitchColors.danger),
                ),
              ],
              const SizedBox(height: StitchSpacing.xl),
              StitchButton(
                label: _saving ? 'Saving...' : l10n.save,
                minHeight: StitchSizes.primaryButtonHeight,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
