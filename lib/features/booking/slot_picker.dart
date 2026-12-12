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
        _DayStrip(today: today, day: day, onDay: onDay),
        const SizedBox(height: Gap.lg),
        Text('Pilih jam (WIB)', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        _Slots(slots: slots, selected: selected, onSlot: onSlot, onRetry: onRetry),
      ],
    );
  }
}

/// Deretan kartu tanggal yang bisa digulir ke samping: hari singkat di atas, angka besar di bawah.
class _DayStrip extends StatelessWidget {
  final DateTime today;
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  const _DayStrip({required this.today, required this.day, required this.onDay});

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5);
    return SizedBox(
      height: 76 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pickerDays,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.sm),
        itemBuilder: (context, i) {
          final d = today.add(Duration(days: i));
          return _DayCard(day: d, selected: d == day, onTap: () => onDay(d));
        },
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;
  const _DayCard({required this.day, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    final fg = selected ? s.onPrimary : s.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: '${dayNames[day.weekday - 1]} ${formatDay(day)}${selected ? ', terpilih' : ''}',
      child: ExcludeSemantics(
        child: Material(
          key: Key('day-${isoDate(day)}'),
          color: selected ? s.primary : s.surfaceContainerHighest,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(dayNames[day.weekday - 1].substring(0, 3), style: t.textTheme.labelLarge?.copyWith(color: fg)),
                    Text('${day.day}', style: t.textTheme.titleLarge?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),
        ),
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
    Widget chips(List<Slot> items) => Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final s in items)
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
    // Jam yang banyak dikelompokkan Pagi/Siang/Sore (WIB) agar mudah dipindai.
    if (list.length <= 6) return chips(list);
    String part(Slot s) {
      final h = int.parse(formatWibTime(s.startsAt).substring(0, 2));
      return h < 11 ? 'Pagi' : (h < 15 ? 'Siang' : 'Sore');
    }
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in const ['Pagi', 'Siang', 'Sore'])
          if (list.any((s) => part(s) == p)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs, top: Gap.xs),
              child: Text(p, style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ),
            chips([for (final s in list) if (part(s) == p) s]),
            const SizedBox(height: Gap.sm),
          ],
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
