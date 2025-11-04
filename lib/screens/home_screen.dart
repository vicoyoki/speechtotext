import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:summa_ai/auth/auth_service.dart';
import 'package:summa_ai/models/meeting.dart';
import 'package:summa_ai/screens/meeting_detail_screen.dart';
import 'package:summa_ai/screens/record_screen.dart';
import 'package:summa_ai/services/firestore_service.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:summa_ai/widgets/custom_textfield.dart';
import 'package:summa_ai/services/storage_service.dart';

import 'package:path/path.dart' as p;
import 'package:summa_ai/providers/theme_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isUploading = false;
  PlatformFile? _pickedFile;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showThemeDialog(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pengaturan Tema'),
          content: SwitchListTile(
            title: const Text('Mode Gelap'),
            value: themeProvider.themeMode == ThemeMode.dark,
            onChanged: (isDark) {
              themeProvider.setTheme(isDark ? ThemeMode.dark : ThemeMode.light);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;

    final file = result.files.single;
    final allowedExtensions = ['.m4a', '.mp3', '.wav', '.aac', '.flac', '.ogg', '.opus'];
    final extension = p.extension(file.path!).toLowerCase();

    if (!allowedExtensions.contains(extension)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Format file tidak didukung. Silakan pilih file audio.')),
      );
      return;
    }

    setState(() {
      _pickedFile = file;
    });
    _showUploadTitleDialog();
  }

  Future<void> _showUploadTitleDialog() async {
    final titleController = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      barrierDismissible: false, 
      builder: (context) => AlertDialog(
        title: const Text('Beri Nama Rekaman Anda'),
        content: CustomTextField(
          controller: titleController,
          hintText: 'Judul Meeting',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context, null); 
            },
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (titleController.text.isNotEmpty) {
                Navigator.pop(context, titleController.text);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Judul tidak boleh kosong.')),
                );
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (title != null && title.isNotEmpty) {
      _uploadAndProcessFile(title);
    } else {
      setState(() {
        _pickedFile = null;
      });
    }
  }

  Future<void> _uploadAndProcessFile(String title) async {
    if (_pickedFile == null || _pickedFile!.path == null) return;

    setState(() => _isUploading = true);

    final user = Provider.of<AuthService>(context, listen: false).currentUser;
    if (user == null) {
      setState(() => _isUploading = false);
      return;
    }

    final firestoreService = FirestoreService();
    final isUnique = await firestoreService.isTitleUnique(title, user.uid);
    if (!isUnique) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul rekaman sudah ada. Silakan gunakan judul lain.')),
      );
      setState(() => _isUploading = false);
      return;
    }

    final storageService = StorageService();
    const uuid = Uuid();
    final meetingId = uuid.v4();

    try {
      final initialMeeting = Meeting(
        id: meetingId,
        title: title,
        timestamp: DateTime.now(),
        audioUrl: '',
        transcript: 'Transkripsi sedang diproses...', 
        summary: 'Ringkasan sedang diproses...', 
        userId: user.uid,
      );
      await firestoreService.saveMeeting(initialMeeting);

      final audioUrl = await storageService.uploadAudio(_pickedFile!.path!, user.uid, meetingId);
      if (audioUrl == null) throw Exception('Gagal mengupload audio.');

      await FirebaseFirestore.instance.collection("meetings").doc(meetingId).update({
        "audioUrl": audioUrl,
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rekaman berhasil diunggah! Proses AI berjalan di latar belakang.')),
      );
    } catch (e) {
      print("Error saat mengunggah: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan: $e')),
      );
      await firestoreService.deleteMeeting(meetingId);
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _pickedFile = null;
        });
      }
    }
  }

  Future<bool> _showDiscardUploadWarning() async {
    if (_pickedFile != null) {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Batalkan Unggahan?'),
          content: const Text('Anda telah memilih file untuk diunggah. Apakah Anda yakin ingin membatalkannya?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Tidak'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
                setState(() {
                  _pickedFile = null;
                });
              },
              child: const Text('Ya, Batalkan'),
            ),
          ],
        ),
      );
      return result ?? false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final firestoreService = FirestoreService();
    final user = authService.currentUser;

    return PopScope(
      canPop: _pickedFile == null,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        final shouldPop = await _showDiscardUploadWarning();
        if (shouldPop) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Riwayat Meeting'),
          actions: [
            IconButton(
              icon: const Icon(Icons.brightness_6_outlined),
              onPressed: () => _showThemeDialog(context),
              tooltip: 'Ganti Tema',
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () => authService.signOut(),
              tooltip: 'Logout',
            ),
          ],
        ),
        body: _isUploading
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 20),
                    Text('Mengunggah rekaman...'),
                  ],
                ),
              )
            : user == null
                ? const Center(child: Text('Pengguna tidak ditemukan.'))
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Cari berdasarkan judul...',
                            prefixIcon: const Icon(Icons.search),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: StreamBuilder<List<Meeting>>(
                          stream: firestoreService.getMeetings(user.uid),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) {
                              return const Center(child: CircularProgressIndicator());
                            }
                            if (snapshot.hasError) {
                              return Center(child: Text('Error: ${snapshot.error}'));
                            }
                            if (!snapshot.hasData || snapshot.data!.isEmpty) {
                              return const Center(
                                child:
                                    Text(
                                  'Belum ada rekaman meeting.\nTekan tombol + untuk memulai.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 16, color: Colors.grey),
                                ),
                              );
                            }

                            final meetings = snapshot.data!.where((meeting) {
                              final title = meeting.title.toLowerCase();
                              final query = _searchQuery.toLowerCase();
                              return title.contains(query);
                            }).toList();

                            return AnimationLimiter(
                              child: ListView.builder(
                                itemCount: meetings.length,
                                itemBuilder: (context, index) {
                                  final meeting = meetings[index];
                                  return AnimationConfiguration.staggeredList(
                                    position: index,
                                    duration: const Duration(milliseconds: 375),
                                    child: SlideAnimation(
                                      verticalOffset: 50.0,
                                      child: FadeInAnimation(
                                        child: Card(
                                  elevation: 0,
                                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          child: ListTile(
                                            contentPadding: const EdgeInsets.all(16),
                                            title: Text(
                                              meeting.title,
                                              style: const TextStyle(fontWeight: FontWeight.bold),
                                            ),
                                            subtitle: Text(
                                              DateFormat('d MMMM yyyy, HH:mm').format(meeting.timestamp),
                                            ),
                                            trailing: const Icon(Icons.chevron_right),
                                            onTap: () {
                                              Navigator.push(
                                                context,
                                                CupertinoPageRoute(
                                                  builder: (context) => MeetingDetailScreen(meeting: meeting),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
        floatingActionButton: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FloatingActionButton(
              onPressed: () {
                Navigator.push(
                  context,
                  CupertinoPageRoute(builder: (context) => const RecordScreen()),
                );
              },
              tooltip: 'Rekam Meeting Baru',
              heroTag: 'record',
              child: const Icon(Icons.add),
            ),
            const SizedBox(height: 16),
            FloatingActionButton(
              onPressed: _pickFile,
              tooltip: 'Unggah Rekaman',
              heroTag: 'upload',
              child: const Icon(Icons.upload_file),
            ),
          ],
        ),
      ),
    );
  }
}
