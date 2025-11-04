import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:uuid/uuid.dart';

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Future<String?> uploadAudio(String filePath, String userId, String fileName) async {
    try {
      File file = File(filePath);
      String fullPath = 'audio/$userId/$fileName.wav';

      await _storage.ref(fullPath).putFile(file);

      String downloadURL = await _storage.ref(fullPath).getDownloadURL();
      return downloadURL;
    } catch (e) {
      print("Error uploading audio: $e");
      return null;
    }
  }

  Future<void> deleteAudio(String audioUrl) async {
    try {
      final Reference storageRef = _storage.refFromURL(audioUrl);
      
      await storageRef.delete();
      print("Audio deleted from Storage: ${storageRef.fullPath}");
    } catch (e) {
      print("Error deleting audio: $e");
    }
  }
}