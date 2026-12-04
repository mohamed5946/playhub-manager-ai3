import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_text_field.dart';
import '../../data/models/partition.dart';
import '../../data/models/partition_status.dart';
import '../../data/models/room_class.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../partitions/live_sessions_controller.dart';
import '../../core/widgets/gradient_button.dart';

/// إضافة أو تعديل وحدة Partition — غرفة بجهاز واحد.
class PartitionEditorDialog extends ConsumerStatefulWidget {
  const PartitionEditorDialog({super.key, this.existing, this.suggestedNumber});

  final Partition? existing;
  final int? suggestedNumber;

  @override
  ConsumerState<PartitionEditorDialog> createState() =>
      _PartitionEditorDialogState();
}

class _PartitionEditorDialogState extends ConsumerState<PartitionEditorDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? 'Partition ${widget.suggestedNumber ?? 1}',
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.existing?.deviceModel ?? '',
  );
  late final TextEditingController _rate = TextEditingController(
    text: widget.existing == null || widget.existing!.hourlyRate == null
        ? ''
        : Money.number(widget.existing!.hourlyRate!),
  );
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes ?? '');

  late String _deviceType = widget.existing?.deviceType ?? 'PS4';

  late RoomClass _roomClass = widget.existing?.roomClass ?? RoomClass.standard;

  late PartitionStatus _status =
      widget.existing?.status ?? PartitionStatus.available;

  String? _error;

  bool _busy = false;

  static const List<String> _deviceTypes = <String>['PS4', 'PS5', 'PS3'];

  @override
  void dispose() {
    _name.dispose();
    _model.dispose();
    _rate.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اسم الغرفة مطلوب');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final repository = ref.read(partitionRepositoryProvider);
    final audit = ref.read(auditServiceProvider);
    final rate =
        _rate.text.trim().isEmpty ? null : Money.parsePiasters(_rate.text);
    if (_rate.text.trim().isNotEmpty && rate == null) {
      setState(() {
        _busy = false;
        _error = 'سعر الساعة غير صالح';
      });
      return;
    }
    final actor =
        ref.read(authControllerProvider).valueOrNull?.user?.username ?? '—';
    final actorId =
        ref.read(authControllerProvider).valueOrNull?.user?.id;

    if (widget.existing == null) {
      final id = await repository.create(
        name: _name.text,
        deviceType: _deviceType,
        deviceModel: _model.text.trim().isEmpty ? null : _model.text.trim(),
        hourlyRate: rate,
        roomClass: _roomClass,
        status: _status,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      );
      await audit.record(
        action: 'إضافة Partition',
        actor: actor,
        actorUserId: actorId,
        entityType: 'partition',
        entityId: id,
        details: '${_name.text} — $_deviceType',
        afterJson: <String, Object?>{
          'name': _name.text,
          'device_type': _deviceType,
          'room_class': _roomClass.name,
          'hourly_rate_piasters': rate,
          'status': _status.name,
        },
      );
    } else {
      await repository.update(
        widget.existing!.id,
        name: _name.text,
        deviceType: _deviceType,
        deviceModel: _model.text.trim().isEmpty ? null : _model.text.trim(),
        hourlyRate: rate,
        clearHourlyRate: rate == null,
        roomClass: _roomClass,
        status: _status,
        notes: _notes.text.trim(),
      );
      await audit.record(
        action: 'تعديل Partition',
        actor: actor,
        actorUserId: actorId,
        entityType: 'partition',
        entityId: widget.existing!.id,
        details: '${_name.text} — $_deviceType',
        beforeJson: <String, Object?>{
          'name': widget.existing!.name,
          'device_type': widget.existing!.deviceType,
          'room_class': widget.existing!.roomClass.name,
          'hourly_rate_piasters': widget.existing!.hourlyRate,
          'status': widget.existing!.status.name,
        },
        afterJson: <String, Object?>{
          'name': _name.text,
          'device_type': _deviceType,
          'room_class': _roomClass.name,
          'hourly_rate_piasters': rate,
          'status': _status.name,
        },
      );
    }

    await ref.read(liveSessionsProvider.notifier).reload();
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.existing == null
                    ? 'إضافة Partition جديد'
                    : 'تعديل ${widget.existing!.name}',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: 6),
            const Text(
              'كل Partition غرفة واحدة بها جهاز PlayStation واحد.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 18),
            AppTextField(
              controller: _name,
              label: 'رقم / اسم الـ Partition',
              hint: 'مثال: Partition 5 أو غرفة VIP',
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _deviceType,
              dropdownColor: AppColors.surfaceElevated,
              decoration: const InputDecoration(labelText: 'نوع الجهاز'),
              items: <DropdownMenuItem<String>>[
                for (final type in _deviceTypes)
                  DropdownMenuItem<String>(value: type, child: Text(type)),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _deviceType = value);
                }
              },
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _model,
              label: 'موديل الجهاز (اختياري)',
              hint: 'مثال: PS4 Slim',
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: AppTextField(
                    controller: _rate,
                    label: 'سعر الساعة (EGP)',
                    hint: 'فارغ = السعر العام',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<RoomClass>(
                    value: _roomClass,
                    dropdownColor: AppColors.surfaceElevated,
                    decoration: const InputDecoration(labelText: 'صفة الغرفة'),
                    items: <DropdownMenuItem<RoomClass>>[
                      for (final item in RoomClass.values)
                        DropdownMenuItem<RoomClass>(
                          value: item,
                          child: Text(item.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _roomClass = value);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PartitionStatus>(
              value: _status,
              dropdownColor: AppColors.surfaceElevated,
              decoration: const InputDecoration(labelText: 'الحالة'),
              items: <DropdownMenuItem<PartitionStatus>>[
                for (final item in PartitionStatus.values)
                  DropdownMenuItem<PartitionStatus>(
                    value: item,
                    child: Text(item.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _status = value);
                }
              },
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _notes,
              label: 'ملاحظات (اختياري)',
              maxLines: 2,
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _busy ? null : _save,
                  isLoading: _busy,
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}
