import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../models/clinic.dart';
import 'clinic_widgets.dart';

const searchDebounce = Duration(milliseconds: 350);

class SearchScreen extends StatefulWidget {
  final int? initialSpecialty;
  const SearchScreen({super.key, this.initialSpecialty});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late ClinicFilter _filter = ClinicFilter(
    specialtyId: widget.initialSpecialty,
  );
  bool _directory = false;
  Timer? _debounce;
  int _generation = 0; // hanya jawaban permintaan terbaru yang dipakai

  List<ClinicSummary> _clinics = [];
  List<DirectoryClinic> _entries = [];
  List<Specialty> _specialties = [];
  // Filter dan mode yang menghasilkan daftar yang sedang tampil (bukan yang menunggu debounce).
  late ClinicFilter _applied = _filter;
  bool _appliedDirectory = false;
  bool _loaded = false; // ada hasil untuk mode ini (boleh kosong)
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;

  CatalogRepository get _repo => context.read<CatalogRepository>();

  @override
  void initState() {
    super.initState();
    _repo
        .specialties()
        .then((s) {
          if (mounted) setState(() => _specialties = s);
        })
        .catchError((_) {});
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, _run);
  }

  void _change(ClinicFilter f) {
    setState(() => _filter = f);
    _run();
  }

  void _setDirectory(bool directory) {
    if (directory == _directory) return;
    setState(() {
      _directory = directory;
      _loaded = false; // daftar mode lain tidak ditampilkan sebagai hasil mode ini
    });
    _run();
  }

  /// Memuat halaman pertama. Hasil lama tetap tampil sampai hasil baru tiba.
  Future<void> _run() async {
    _debounce?.cancel();
    final gen = ++_generation;
    final filter = _filter;
    final directory = _directory;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      if (directory) {
        final r = await _repo.directory(query: filter.query);
        if (!mounted || gen != _generation) return;
        setState(() {
          _entries = r;
          _hasMore = r.length >= directoryPageSize;
        });
      } else {
        final r = await _repo.search(filter);
        if (!mounted || gen != _generation) return;
        setState(() {
          _clinics = r;
          _hasMore = r.length >= catalogPageSize;
        });
      }
      setState(() {
        _applied = filter;
        _appliedDirectory = directory;
        _loaded = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Halaman berikutnya selalu memakai filter dari daftar yang tampil.
  Future<void> _more() async {
    if (_loadingMore || _loading) return;
    final gen = _generation;
    final filter = _applied;
    setState(() => _loadingMore = true);
    try {
      if (_appliedDirectory) {
        final r = await _repo.directory(
          query: filter.query,
          offset: _entries.length,
        );
        if (!mounted || gen != _generation) return;
        setState(() {
          _entries = [..._entries, ...r];
          _hasMore = r.length >= directoryPageSize;
          _loadingMore = false;
        });
      } else {
        final r = await _repo.search(filter, offset: _clinics.length);
        if (!mounted || gen != _generation) return;
        setState(() {
          _clinics = [..._clinics, ...r];
          _hasMore = r.length >= catalogPageSize;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cari klinik')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.edge, Gap.sm, Gap.edge, Gap.xxl),
            children: [
              TextField(
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Nama klinik, dokter, atau spesialis',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) {
                  _filter = _filter.copyWith(query: v);
                  _schedule();
                },
                onSubmitted: (_) => _run(),
              ),
              const SizedBox(height: Gap.md),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Terdaftar')),
                  ButtonSegment(value: true, label: Text('Belum bergabung')),
                ],
                selected: {_directory},
                onSelectionChanged: (s) => _setDirectory(s.first),
              ),
              if (!_directory) _filters(context),
              const SizedBox(height: Gap.lg),
              _results(context),
              if (_directory && _loaded && _error == null)
                const OsmAttribution(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _filter.district,
                  decoration: const InputDecoration(labelText: 'Kecamatan'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua')),
                    for (final d in medanDistricts)
                      DropdownMenuItem(
                        value: d,
                        child: Text(d, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => _change(_filter.copyWith(district: v)),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: ValueKey('spesialis-${_specialties.length}-${_filter.specialtyId}'),
                  isExpanded: true,
                  initialValue:
                      _specialties.any((s) => s.id == _filter.specialtyId)
                      ? _filter.specialtyId
                      : null,
                  decoration: const InputDecoration(labelText: 'Spesialis'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua')),
                    for (final s in _specialties)
                      DropdownMenuItem(
                        value: s.id,
                        child: Text(s.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => _change(_filter.copyWith(specialtyId: v)),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: Gap.sm,
            children: [
              FilterChip(
                label: const Text('Buka hari ini'),
                selected: _filter.openToday,
                onSelected: (v) => _change(_filter.copyWith(openToday: v)),
              ),
              FilterChip(
                label: const Text('Nilai tertinggi'),
                selected: _filter.sort == 'rating',
                onSelected: (v) =>
                    _change(_filter.copyWith(sort: v ? 'rating' : 'name')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context) {
    final snap = _error != null && !_loading
        ? AsyncSnapshot<int>.withError(ConnectionState.done, _error!)
        : (_loading && !_loaded)
        ? const AsyncSnapshot<int>.waiting()
        : const AsyncSnapshot<int>.withData(ConnectionState.done, 0);
    final refreshing = _loading && _loaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Indikator tipis: hasil lama tetap tampil sampai hasil baru tiba.
        if (refreshing)
          const Padding(
            padding: EdgeInsets.only(bottom: Gap.sm),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        AsyncView<int>(
          snapshot: snap,
          onRetry: _run,
          isEmpty: (_) => _directory ? _entries.isEmpty : _clinics.isEmpty,
          emptyTitle: 'Klinik tidak ditemukan',
          emptyMessage: 'Ubah kata kunci atau longgarkan filter.',
          builder: (context, _) => Column(
            children: [
              if (_directory)
                for (final e in _entries) ...[
                  DirectoryCard(clinic: e),
                  const SizedBox(height: Gap.md),
                ]
              else
                for (final c in _clinics) ...[
                  ClinicCard(clinic: c),
                  const SizedBox(height: Gap.md),
                ],
              if (_hasMore)
                _loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(Gap.md),
                        child: CircularProgressIndicator(),
                      )
                    : OutlinedButton(
                        onPressed: refreshing ? null : _more,
                        child: const Text('Muat lebih banyak'),
                      ),
            ],
          ),
        ),
      ],
    );
  }
}
