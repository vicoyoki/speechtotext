
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:summa_ai/auth/auth_service.dart'; 
import 'package:summa_ai/models/meeting.dart'; 
import 'package:summa_ai/services/firestore_service.dart'; 
import 'package:summa_ai/services/storage_service.dart'; 
import 'package:summa_ai/widgets/custom_textfield.dart'; 

class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final AudioRecorder _audioRecorder = AudioRecorder();
  final TextEditingController _titleController = TextEditingController();
  final FirebaseFirestore _db = FirebaseFirestore.instance; 
  bool _isRecording = false;
  bool _isPaused = false;
  bool _isProcessing = false;
  String? _audioPath;
  Timer? _timer;
  int _recordDuration = 0;
  bool _summarize = true; 

  @override
  void initState() {
    super.initState();
    _checkPermission();
  }

  Future<void> _checkPermission() async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      throw Exception('Izin mikrofon tidak diberikan');
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        _audioPath = '${dir.path}/${const Uuid().v4()}.m4a';
        
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000), 
          path: _audioPath!,
        );

        setState(() {
          _isRecording = true;
          _isPaused = false;
          _recordDuration = 0;
        });

        _timer = Timer.periodic(const Duration(seconds: 1), (timer) { 
          setState(() => _recordDuration++);
        });
      }
    } catch (e) {
      print('Error memulai rekaman: $e');
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _audioRecorder.stop();
      _timer?.cancel();
      setState(() {
        _isRecording = false;
        _isPaused = false;
        _audioPath = path;
      });
    } catch (e) {
      print('Error menghentikan rekaman: $e');
    }
  }

  Future<void> _pauseRecording() async {
    try {
      await _audioRecorder.pause();
      _timer?.cancel();
      setState(() {
        _isPaused = true;
      });
    } catch (e) {
      print('Error menjeda rekaman: $e');
    }
  }

  Future<void> _resumeRecording() async {
    try {
      await _audioRecorder.resume();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) { 
        setState(() => _recordDuration++);
      });
      setState(() {
        _isPaused = false;
      });
    } catch (e) {
      print('Error melanjutkan rekaman: $e');
    }
  }

  void _showSaveDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simpan Rekaman'),
        content: CustomTextField(
          controller: _titleController,
          hintText: 'Judul Meeting',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _processAndSave();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _processAndSave() async {
    if (_audioPath == null) return;

    if (_titleController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul rekaman tidak boleh kosong.')),
      );
      return;
    }

    setState(() => _isProcessing = true);

    final user = Provider.of<AuthService>(context, listen: false).currentUser;
    if (user == null) {
      setState(() => _isProcessing = false);
      return;
    }

    final firestoreService = FirestoreService();

    final isUnique = await firestoreService.isTitleUnique(_titleController.text, user.uid);
    if (!isUnique) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul rekaman sudah ada. Silakan gunakan judul lain.')),
      );
      setState(() => _isProcessing = false);
      return;
    }

    final storageService = StorageService();
    const uuid = Uuid();
    final meetingId = uuid.v4(); 

    try {
      final initialMeeting = Meeting(
        id: meetingId,
        title: _titleController.text,
        timestamp: DateTime.now(),
        audioUrl: '', 
        transcript: 'Transkripsi sedang diproses...',
        summary: _summarize ? 'Ringkasan sedang diproses...' : 'Ringkasan tidak diminta.',
        userId: user.uid,
      );
      await firestoreService.saveMeeting(initialMeeting);

      final audioUrl = await storageService.uploadAudio(_audioPath!, user.uid, meetingId);
      if (audioUrl == null) throw Exception('Gagal mengupload audio.');
      
      await _db.collection("meetings").doc(meetingId).update({
        "audioUrl": audioUrl,
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rekaman berhasil diunggah! Proses AI berjalan di latar belakang.')),
      );
      Navigator.pop(context); 

    } catch (e) {
      print("Error saat memproses: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan: $e')),
      );
      await firestoreService.deleteMeeting(meetingId);
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _handleRecordButtonPress() {
    if (_audioPath != null) {
      _showSaveDialog();
    } else {
      _startRecording();
    }
  }

  void _showDiscardWarning() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buang Rekaman?'),
        content: const Text('Anda memiliki rekaman yang belum disimpan. Apakah Anda yakin ingin memulai rekaman baru dan membuang yang lama?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _audioPath = null;
                _recordDuration = 0;
              });
              _startRecording();
            },
            child: const Text('Buang'),
          ),
        ],
      ),
    );
  }

  void _showStopWarning() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hentikan Rekaman?'),
        content: const Text('Apakah Anda yakin ingin menghentikan rekaman?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _stopRecording();
            },
            child: const Text('Hentikan'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showExitWarning() async {
    if (_audioPath != null && !_isRecording) {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Buang Rekaman?'),
          content: const Text('Anda memiliki rekaman yang belum disimpan. Apakah Anda yakin ingin keluar dan membuang rekaman ini?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Keluar'),
            ),
          ],
        ),
      );
      return result ?? false;
    } else if (_isRecording) {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hentikan Rekaman?'),
          content: const Text('Rekaman sedang berjalan. Apakah Anda yakin ingin keluar dan menghentikan rekaman?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
                _stopRecording();
              },
              child: const Text('Keluar & Hentikan'),
            ),
          ],
        ),
      );
      return result ?? false;
    }
    return true;
  }

  @override
  void dispose() {
    _audioRecorder.dispose();
    _timer?.cancel();
    _titleController.dispose();
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final minutes = (seconds / 60).floor().toString().padLeft(2, '0');
    final remainingSeconds = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$remainingSeconds';
  }

  @override
  Widget build(BuildContext context) {
    bool hasUnsavedRecording = !_isRecording && _audioPath != null;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        final shouldPop = await _showExitWarning();
        if (shouldPop) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rekam Meeting'),
        ),
        body: Center(
          child: _isProcessing
              ? const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 20),
                    Text('Mengunggah rekaman...', textAlign: TextAlign.center),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _formatDuration(_recordDuration),
                      style: Theme.of(context).textTheme.displayMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 40),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (Widget child, Animation<double> animation) {
                        return FadeTransition(opacity: animation, child: child);
                      },
                      child: Row(
                        key: ValueKey<bool>(_isRecording),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: _isRecording
                            ? [
                                GestureDetector(
                                  onTap: _isPaused ? _resumeRecording : _pauseRecording,
                                  child: Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.primary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.2),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5),
                                        )
                                      ]
                                    ),
                                    child: Icon(
                                      _isPaused ? Icons.play_arrow : Icons.pause,
                                      color: Colors.white,
                                      size: 50,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 20.0),
                                  child: GestureDetector(
                                    onTap: _showStopWarning,
                                    child: Container(
                                      width: 80,
                                      height: 80,
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade400,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.2),
                                            blurRadius: 10,
                                            offset: const Offset(0, 5),
                                          )
                                        ]
                                      ),
                                      child: const Icon(
                                        Icons.stop,
                                        color: Colors.white,
                                        size: 40,
                                      ),
                                    ),
                                  ),
                                ),
                              ]
                            : [
                                GestureDetector(
                                  onTap: _handleRecordButtonPress,
                                  child: Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      color: hasUnsavedRecording ? Colors.blue.shade400 : Theme.of(context).colorScheme.primary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.2),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5),
                                        )
                                      ]
                                    ),
                                    child: Icon(
                                      hasUnsavedRecording ? Icons.save : Icons.mic,
                                      color: Colors.white,
                                      size: 50,
                                    ),
                                  ),
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 40),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Buat Ringkasan AI'),
                        Switch(
                          value: _summarize,
                          onChanged: (value) {
                            setState(() {
                              _summarize = value;
                            });
                          },
                        ),
                      ],
                    )
                  ],
                ),
        ),
      ),
    );
  }
}
