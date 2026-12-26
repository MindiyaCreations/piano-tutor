import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/song.dart';

/// Service for interacting with Firebase Firestore
class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Fetch all songs from Firestore
  Future<List<Song>> fetchSongs() async {
    try {
      final snapshot = await _firestore
          .collection('songs')
          .orderBy('name')
          .get();

      return snapshot.docs
          .map((doc) => Song.fromFirestore(doc.id, doc.data()))
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch songs: $e');
    }
  }

  /// Fetch songs filtered by required octave count
  Future<List<Song>> fetchSongsForOctaves(int numOctaves) async {
    try {
      final snapshot = await _firestore
          .collection('songs')
          .where('num_octaves', isLessThanOrEqualTo: numOctaves)
          .orderBy('num_octaves')
          .orderBy('name')
          .get();

      return snapshot.docs
          .map((doc) => Song.fromFirestore(doc.id, doc.data()))
          .toList();
    } catch (e) {
      // Fallback: fetch all and filter locally
      final all = await fetchSongs();
      return all.where((s) => s.numOctaves <= numOctaves).toList();
    }
  }

  /// Fetch a single song by ID
  Future<Song?> fetchSong(String id) async {
    try {
      final doc = await _firestore.collection('songs').doc(id).get();
      if (doc.exists) {
        return Song.fromFirestore(doc.id, doc.data()!);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to fetch song: $e');
    }
  }
}
