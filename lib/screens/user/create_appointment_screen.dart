import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/doctor_model.dart';
import '../../models/appointment_model.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';

class CreateAppointmentScreen extends StatefulWidget {
  final String? userId;
  final String? userName;
  final DoctorModel? preselectedDoctor;

  const CreateAppointmentScreen({
    Key? key,
    this.userId,
    this.userName,
    this.preselectedDoctor,
  }) : super(key: key);

  @override
  _CreateAppointmentScreenState createState() => _CreateAppointmentScreenState();
}

class _CreateAppointmentScreenState extends State<CreateAppointmentScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();

  DoctorModel? _selectedDoctor;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _selectedTime = const TimeOfDay(hour: 9, minute: 0);

  String? _userId;
  String? _userName;

  bool _isLoading = true;
  List<DoctorModel> _doctors = [];
  Map<String, List<String>> _availableTimes = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([_loadUserData(), _loadDoctors()]);
    if (widget.preselectedDoctor != null) {
      setState(() {
        _selectedDoctor = widget.preselectedDoctor;
        _updateAvailableTimes();
      });
    } else if (_doctors.isNotEmpty) {
      setState(() {
        _selectedDoctor = _doctors.first;
        _updateAvailableTimes();
      });
    }
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _loadUserData() async {
    if (widget.userId != null && widget.userName != null) {
      setState(() {
        _userId = widget.userId;
        _userName = widget.userName;
      });
      return;
    }
    try {
      final userModel = await _authService.getCurrentUserModel();
      if (mounted && userModel != null) {
        setState(() {
          _userId = userModel.uid;
          _userName = userModel.name;
        });
      } else {
        setState(() {
          _userId = '';
          _userName = 'Unknown';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _userId = '';
          _userName = 'Unknown';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading user data: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _loadDoctors() async {
    try {
      await _firestoreService.getDoctors().first.then((doctors) {
        if (mounted) {
          setState(() {
            _doctors = doctors;
            if (_selectedDoctor == null && _doctors.isNotEmpty) {
              _selectedDoctor = _doctors.first;
              _updateAvailableTimes();
            }
          });
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _doctors = [];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading doctors: ${e.toString()}')),
        );
      }
    }
  }

  void _updateAvailableTimes() {
    if (_selectedDoctor == null) {
      setState(() {
        _availableTimes = {};
      });
      return;
    }
    final dayOfWeek = DateFormat('EEEE').format(_selectedDate);
    final schedule = _selectedDoctor!.schedule[dayOfWeek] ?? [];
    setState(() {
      _availableTimes = {dayOfWeek: schedule};
    });
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      _updateAvailableTimes();
    }
  }
  
  bool _isFormValid() {
    return _selectedDoctor != null &&
           _userId != null &&
           _userName != null &&
           _userId!.isNotEmpty &&
           _userName!.isNotEmpty &&
           _formKey.currentState?.validate() == true;
  }

  Future<void> _createAppointment() async {
    if (!_isFormValid()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data dokter atau pengguna tidak lengkap')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final dateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final appointment = AppointmentModel(
        id: '',
        userId: _userId!,
        userName: _userName!,
        doctorId: _selectedDoctor!.id,
        doctorName: _selectedDoctor!.name,
        dateTime: dateTime,
        status: 'pending',
        notes: _notesController.text.trim(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await _firestoreService.createAppointment(appointment);

      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Berhasil'),
            content: const Text(
              'Janji temu berhasil dibuat. Status janji temu Anda adalah "menunggu konfirmasi".'
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error membuat janji temu: ${e.toString()}')),
        );
      }
    }
  }

@override
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(
      title: const Text('Buat Janji Temu'),
    ),
    body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pilih Dokter',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_selectedDoctor != null)
                    _buildSelectedDoctorCard()
                  else
                    _buildDoctorDropdown(),
                  const SizedBox(height: 24),
                  const Text(
                    'Pilih Tanggal',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => _selectDate(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.calendar_today,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate),
                            style: const TextStyle(fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Pilih Waktu',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => _selectTime(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _selectedTime.format(context),
                            style: const TextStyle(fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Catatan (opsional)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Tambahkan catatan untuk dokter...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading || !_isFormValid() ? null : _createAppointment,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Buat Janji Temu',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}

// Perbarui _selectTime untuk mendukung 24 jam
Future<void> _selectTime(BuildContext context) async {
  showTimePicker(
    context: context,
    initialTime: _selectedTime,
    builder: (context, child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      );
    },
  ).then((TimeOfDay? picked) {
    if (picked != null && picked != _selectedTime) {
      setState(() {
        _selectedTime = picked;
      });
    }
  });
}

  Widget _buildSelectedDoctorCard() {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedDoctor!.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _selectedDoctor!.specialization,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() {
                  _selectedDoctor = null;
                  _availableTimes = {};
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDoctorDropdown() {
    return DropdownButtonFormField<String>(
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        hintText: 'Pilih Dokter',
      ),
      items: _doctors.map((doctor) {
        return DropdownMenuItem<String>(
          value: doctor.id,
          child: Text('${doctor.name} (${doctor.specialization})'),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          final doctor = _doctors.firstWhere((doc) => doc.id == value);
          setState(() {
            _selectedDoctor = doctor;
          });
          _updateAvailableTimes();
        }
      },
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Silakan pilih dokter';
        }
        return null;
      },
    );
  }
}