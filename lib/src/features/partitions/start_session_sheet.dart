import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/models/session_type.dart';

/// طلب بدء جلسة بما يختاره الموظف.
class StartSessionRequest {
  const StartSessionRequest({
    required this.sessionType,
    this.players = 1,
    this.fixedMinutes,
    this.fixedAmount,
    this.customerName,
  });

  final SessionType sessionType;
  final int players;

  /// المدة المحددة مسبقًا للجلسة الثابتة.
  final int? fixedMinutes;

  /// سعر الجلسة الثابتة بالأقروش.
  final int? fixedAmount;

  final String? customerName;
}

/// اختيار نوع الجلسة وإعدادها قبل البدء.
class StartSessionSheet extends ConsumerStatefulWidget {
  const StartSessionSheet({
    super.key,
    required this.partitionId,
    required this.effectiveRate,
  });

  final int partitionId;

  /// السعر المطبّق على هذه الوحدة ساعة — بالأقروش.
  final int effectiveRate;

  @override
  ConsumerState<StartSessionSheet> createState() => _StartSessionSheetState();
}

class _StartSessionSheetState extends ConsumerState<StartSessionSheet> {
  SessionType _type = SessionType.payAsYouPlay;

  int _players = 1;

  final TextEditingController _fixedMinutes = TextEditingController();
  final TextEditingController _fixedAmount = TextEditingController();
  final TextEditingController _customerName = TextEditingController();

  @override
  void dispose() {
    _fixedMinutes.dispose();
    _fixedAmount.dispose();
    _customerName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'بدء جلسة',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'السعر المطبّق: ${Money.format(widget.effectiveRate)} / ساعة',
              style:
                  const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ...SessionType.values.map(
              (type) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TypeTile(
                  type: type,
                  selected: type == _type,
                  onTap: () => setState(() => _type = type),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _PlayersStepper(
              value: _players,
              onChanged: (value) => setState(() => _players = value),
            ),
            if (_type == SessionType.fixed) ...<Widget>[
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppTextField(
                      controller: _fixedMinutes,
                      label: 'المدة المحددة (دقيقة)',
                      hint: '60',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      controller: _fixedAmount,
                      label: 'سعر المدة (ج.م)',
                      hint: '30',
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'الحساب يقف عند المدة المحددة ولا يكمل بالساعة بعدها، وتبقى الجلسة مفتوحة حتى إنهائها ودفعها.',
                style: TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
            const SizedBox(height: 14),
            AppTextField(
              controller: _customerName,
              label: 'اسم العميل (اختياري)',
              icon: Icons.person_outline,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop(
                  StartSessionRequest(
                    sessionType: _type,
                    players: _players,
                    fixedMinutes: int.tryParse(_fixedMinutes.text.trim()),
                    fixedAmount: _fixedAmount.text.trim().isEmpty
                        ? null
                        : Money.parsePiasters(_fixedAmount.text),
                    customerName: _customerName.text.trim().isEmpty
                        ? null
                        : _customerName.text.trim(),
                  ),
                );
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: const Text('ابدأ الجلسة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final SessionType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: selected ? AppColors.accent : null,
      glow: selected,
      background: selected
          ? AppColors.accent.withOpacity(0.08)
          : AppColors.surface.withOpacity(0.86),
      child: Row(
        children: <Widget>[
          Icon(
            switch (type) {
              SessionType.payAsYouPlay => Icons.timer_outlined,
              SessionType.fixed => Icons.alarm_on_outlined,
              SessionType.vip => Icons.workspace_premium_outlined,
            },
            size: 20,
            color: selected ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  type.label,
                  style: TextStyle(
                    color: selected ? AppColors.accent : AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  type.description,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            size: 19,
            color: selected ? AppColors.accent : AppColors.textDisabled,
          ),
        ],
      ),
    );
  }
}

class _PlayersStepper extends StatelessWidget {
  const _PlayersStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Text(
          'عدد اللاعبين',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        IconButton(
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
          color: AppColors.accent,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '$value',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          onPressed: () => onChanged(value + 1),
          icon: const Icon(Icons.add_circle_outline),
          color: AppColors.accent,
        ),
      ],
    );
  }
}
