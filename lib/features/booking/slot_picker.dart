import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/patient_repository.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../models/appointment.dart';

/// Hari yang bisa dipilih: hari ini sampai 13 hari lagi (server membatasi sampai 30 hari).
const pickerDays = 14;

/// Pilih tanggal (deretan chip) lalu jam (chip), semuanya dalam WIB.
class SlotPicker extends StatelessWidget {
  final DateTime today; // tanggal murni WIB
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  final AsyncSnapshot<List<Slot>> slots;
  final DateTime? selected;
  final ValueChanged<Slot> onSlot;
  final VoidCallback onRetry;
  const SlotPicker({
    super.key,
    required this.today,
    required this.day,
    required this.onDay,
    required this.slots,
    required this.selected,
    required this.onSlot,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pilih tanggal', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            for (var i = 0; i < pickerDays; i++)
              _DayChip(
                day: today.add(Duration(days: i)),
                selected: today.add(Duration(days: i)) == day,
                onTap: () => onDay(today.add(Duration(days: i))),
              ),
          ],
        ),
        const SizedBox(height: Gap.lg),
        Text('Pilih jam (WIB)', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        _Slots(slots: slots, selected: selected, onSlot: onSlot, onRetry: onRetry),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;
  const _DayChip({required this.day, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final label = '${dayNames[day.weekday - 1].substring(0, 3)} ${day.day}';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: ChoiceChip(
        key: Key('day-${isoDate(day)}'),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        tooltip: formatDay(day),
      ),
    );
  }
}

class _Slots extends StatelessWidget {
  final AsyncSnapshot<List<Slot>> slots;
  final DateTime? selected;
  final ValueChanged<Slot> onSlot;
  final VoidCallback onRetry;
  const _Slots({required this.slots, required this.selected, required this.onSlot, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (slots.hasError || slots.connectionState != ConnectionState.done) {
      return AsyncView<List<Slot>>(snapshot: slots, onRetry: onRetry, builder: (_, _) => const SizedBox.shrink());
    }
    final list = slots.data ?? const [];
    if (list.isEmpty) {
      return Text(
        'Tidak ada jam tersedia pada tanggal ini. Coba tanggal lain.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final s in list)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: ChoiceChip(
              key: Key('slot-${s.startsAt.toUtc().toIso8601String()}'),
              label: Text(formatWibTime(s.startsAt)),
              selected: selected == s.startsAt,
              onSelected: (_) => onSlot(s),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
          ),
      ],
    );
  }
}

/// Memuat jam kosong satu dokter pada satu tanggal. Jawaban yang datang terlambat (tanggal sudah diganti) diabaikan.
mixin SlotLoading<T extends StatefulWidget> on State<T> {
  AsyncSnapshot<List<Slot>> slots = const AsyncSnapshot.waiting();
  int _slotToken = 0;

  /// Dipanggil sesudah jam termuat; [list] null bila gagal.
  void onSlotsLoaded(List<Slot>? list) {}

  Future<void> loadSlots(String doctorId, DateTime day) async {
    final token = ++_slotToken;
    final repo = context.read<PatientRepository>();
    setState(() => slots = const AsyncSnapshot.waiting());
    try {
      final list = await repo.availableSlots(doctorId, day);
      if (!mounted || token != _slotToken) return;
      setState(() => slots = AsyncSnapshot.withData(ConnectionState.done, list));
      onSlotsLoaded(list);
    } catch (e) {
      if (!mounted || token != _slotToken) return;
      setState(() => slots = AsyncSnapshot.withError(ConnectionState.done, e));
      onSlotsLoaded(null);
    }
  }
}
