import 'package:cloud_firestore/cloud_firestore.dart';

class Meeting {
  final String id;
  final String title;
  final DateTime timestamp;
  final String audioUrl;
  final String transcript;
  final String summary;
  final String actionItems;
  final String userId;

  Meeting({
    required this.id,
    required this.title,
    required this.timestamp,
    required this.audioUrl,
    required this.transcript,
    required this.summary,
    this.actionItems = '', 
    required this.userId,
  });

  factory Meeting.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Meeting(
      id: doc.id,
      title: data['title'] ?? '',
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      audioUrl: data['audioUrl'] ?? '',
      transcript: data['transcript'] ?? 'Tidak ada transkrip.',
      summary: data['summary'] ?? 'Tidak ada ringkasan.',
      actionItems: data['actionItems'] ?? '',
      userId: data['userId'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'timestamp': Timestamp.fromDate(timestamp),
      'audioUrl': audioUrl,
      'transcript': transcript,
      'summary': summary,
      'actionItems': actionItems,
      'userId': userId,
    };
  }

  Meeting copyWith({
    String? id,
    String? title,
    DateTime? timestamp,
    String? audioUrl,
    String? transcript,
    String? summary,
    String? actionItems,
    String? userId,
  }) {
    return Meeting(
      id: id ?? this.id,
      title: title ?? this.title,
      timestamp: timestamp ?? this.timestamp,
      audioUrl: audioUrl ?? this.audioUrl,
      transcript: transcript ?? this.transcript,
      summary: summary ?? this.summary,
      actionItems: actionItems ?? this.actionItems,
      userId: userId ?? this.userId,
    );
  }
}