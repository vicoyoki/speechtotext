
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:summa_ai/models/meeting.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<Meeting>> getMeetings(String userId) {
    return _db
        .collection('meetings')
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Meeting.fromFirestore(doc))
            .toList());
  }

  Future<void> saveMeeting(Meeting meeting) {
    return _db
        .collection('meetings')
        .doc(meeting.id)
        .set(meeting.toFirestore());
  }

  Future<void> deleteMeeting(String meetingId) {
    return _db.collection('meetings').doc(meetingId).delete();
  }

  Future<bool> isTitleUnique(String title, String userId) async {
    final query = await _db
        .collection('meetings')
        .where('userId', isEqualTo: userId)
        .where('title', isEqualTo: title)
        .limit(1)
        .get();
    return query.docs.isEmpty;
  }
}
