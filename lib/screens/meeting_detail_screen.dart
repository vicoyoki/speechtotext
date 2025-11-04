
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:summa_ai/models/meeting.dart';
import 'package:summa_ai/services/firestore_service.dart';
import 'package:summa_ai/services/storage_service.dart';
import 'package:audioplayers/audioplayers.dart'; 
import 'package:cloud_functions/cloud_functions.dart'; 
import 'package:share_plus/share_plus.dart'; 

class MeetingDetailScreen extends StatefulWidget {
  final Meeting meeting;

  const MeetingDetailScreen({super.key, required this.meeting});

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen> {
  bool _isDeleting = false;
  final AudioPlayer _audioPlayer = AudioPlayer();
  PlayerState _playerState = PlayerState.stopped;
  StreamSubscription? _playerStateSubscription;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initAudioPlayer();
  }

  void _initAudioPlayer() {
    _playerStateSubscription = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _playerState = state;
        });
      }
    });

    _audioPlayer.onDurationChanged.listen((newDuration) {
      if (mounted) {
        setState(() {
          _duration = newDuration;
        });
      }
    });

    _audioPlayer.onPositionChanged.listen((newPosition) {
      if (mounted) {
        setState(() {
          _position = newPosition;
        });
      }
    });
  }

  Future<void> _playAudio() async {
    if (widget.meeting.audioUrl.isNotEmpty) {
      await _audioPlayer.play(UrlSource(widget.meeting.audioUrl));
    }
  }

  Future<void> _pauseAudio() async {
    await _audioPlayer.pause();
  }

  Future<void> _stopAudio() async {
    await _audioPlayer.stop();
    if (mounted) {
      setState(() {
        _position = Duration.zero;
      });
    }
  }

  Future<void> _seek(Duration position) async {
    await _audioPlayer.seek(position);
  }

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(d.inHours);
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return [if (d.inHours > 0) hours, minutes, seconds].join(':');
  }

  Future<void> _deleteMeeting() async {
    setState(() {
      _isDeleting = true;
    });

    final firestoreService = FirestoreService();
    final storageService = StorageService();

    try {
      await firestoreService.deleteMeeting(widget.meeting.id);

      if (widget.meeting.audioUrl.isNotEmpty) {
        await storageService.deleteAudio(widget.meeting.audioUrl);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rekaman berhasil dihapus!')), 
        );
        Navigator.of(context).pop(); 
      }
    } catch (e) {
      print("Error deleting meeting: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus rekaman: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
      }
    }
  }

  void _showDeleteConfirmationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Rekaman?'),
        content: const Text('Apakah Anda yakin ingin menghapus rekaman ini secara permanen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); 
              _deleteMeeting();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  Future<void> _retryAiProcessing(String task) async {
    try {
      final HttpsCallable callable = FirebaseFunctions.instance.httpsCallable('retryAiProcessing');
      await callable.call(<String, dynamic>{
        'meetingId': widget.meeting.id,
        'task': task,
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Memulai ulang proses AI...')), 
      );
    } catch (e) {
      print("Error retrying AI processing: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memulai ulang proses AI: $e')),
      );
    }
  }

  void _showErrorDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _shareContent() async {
    final subject = widget.meeting.title;
    final text = "Ringkasan Meeting: ${widget.meeting.title}\n\nRingkasan:\n${widget.meeting.summary}\n\nAction Items:\n${widget.meeting.actionItems}\n\nTranskrip Lengkap:\n${widget.meeting.transcript}";
    await Share.share(text, subject: subject);
  }

  Future<void> _showEditDialog() async {
    final titleController = TextEditingController(text: widget.meeting.title);
    final transcriptController = TextEditingController(text: widget.meeting.transcript);
    final summaryController = TextEditingController(text: widget.meeting.summary);

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Rekaman'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Judul'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: transcriptController,
                decoration: const InputDecoration(labelText: 'Transkrip'),
                maxLines: 5,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: summaryController,
                decoration: const InputDecoration(labelText: 'Ringkasan'),
                maxLines: 5,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context, {
                'title': titleController.text,
                'transcript': transcriptController.text,
                'summary': summaryController.text,
              });
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (result != null) {
      final firestoreService = FirestoreService();
      final transcriptChanged = result['transcript']! != widget.meeting.transcript;
      final updatedMeeting = widget.meeting.copyWith(
        title: result['title']!,
        transcript: result['transcript']!,
        summary: transcriptChanged ? 'Ringkasan sedang diproses...' : result['summary']!,
      );
      await firestoreService.saveMeeting(updatedMeeting);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perubahan berhasil disimpan!')), 
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.meeting.title),
        actions: [
          if (_isDeleting)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: CircularProgressIndicator(color: Colors.white),
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: _showEditDialog,
              tooltip: 'Edit',
            ),
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: _shareContent,
              tooltip: 'Bagikan',
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _showDeleteConfirmationDialog,
              tooltip: 'Hapus Rekaman',
            ),
          ]
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 48.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            const SizedBox(height: 16),
            if (widget.meeting.audioUrl.isNotEmpty)
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 48,
                        icon: Icon(
                          _playerState == PlayerState.playing
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                        ),
                        onPressed: _playerState == PlayerState.playing ? _pauseAudio : _playAudio,
                      ),
                      IconButton(
                        iconSize: 48,
                        icon: const Icon(Icons.stop_circle),
                        onPressed: _stopAudio,
                      ),
                    ],
                  ),
                  Slider(
                    min: 0.0,
                    max: _duration.inMilliseconds.toDouble(),
                    value: _position.inMilliseconds.toDouble(),
                    onChanged: (value) {
                      setState(() {
                        _position = Duration(milliseconds: value.toInt());
                      });
                    },
                    onChangeEnd: (value) {
                      _seek(Duration(milliseconds: value.toInt()));
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_formatDuration(_position)),
                        Text(_formatDuration(_duration)),
                      ],
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 24),
            _buildSection(
              context,
              title: 'Ringkasan AI',
              content: widget.meeting.summary,
              icon: Icons.psychology_alt_rounded,
            ),
            const SizedBox(height: 24),
            _buildSection(
              context,
              title: 'Action Items',
              content: widget.meeting.actionItems,
              icon: Icons.checklist_rounded,
            ),
            const SizedBox(height: 24),
            _buildSection(
              context,
              title: 'Transkrip Lengkap',
              content: widget.meeting.transcript,
              icon: Icons.segment_rounded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.meeting.title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.calendar_today, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Text(
              DateFormat('EEEE, d MMMM yyyy').format(widget.meeting.timestamp),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Text(
              DateFormat('HH:mm').format(widget.meeting.timestamp),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSection(BuildContext context, {required String title, required String content, required IconData icon}) {
    bool isError = content.contains('Error') || content.contains('Failed');
    bool isNotRequested = content == 'Ringkasan tidak diminta.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary, size: 24),
            const SizedBox(width: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            if (isError)
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => _retryAiProcessing(title == 'Ringkasan AI' ? 'summarize' : 'transcribe'),
                tooltip: 'Coba Lagi Proses AI',
              ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade300),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: isError
                ? InkWell(
                    onTap: () => _showErrorDialog(title, content),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.red.shade400),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Terjadi kesalahan. Ketuk untuk melihat detail.',
                            style: TextStyle(fontSize: 15, color: Colors.red, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                : isNotRequested
                    ? Center(
                        child: ElevatedButton(
                          onPressed: () => _retryAiProcessing('summarize'),
                          child: const Text('Buat Ringkasan'),
                        ),
                      )
                    : SelectableText(
                        content,
                        style: const TextStyle(fontSize: 15, height: 1.5),
                      ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _playerStateSubscription?.cancel();
    super.dispose();
  }
}
