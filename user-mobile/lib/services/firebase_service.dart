import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Fetch intent response from Firestore
  Future<String?> getIntentResponse(String intentKey) async {
    try {
      final doc = await _firestore.collection('intents').doc(intentKey).get();
      if (doc.exists) {
        return doc.data()?['response'] as String?;
      }
    } catch (e) {
      print('Error fetching intent response: $e');
    }
    return null;
  }

  // Fetch all intents/data from Firestore for RAG context
  Future<Map<String, dynamic>> getAllCollegeData() async {
    try {
      final snapshot = await _firestore.collection('intents').get();
      final Map<String, dynamic> data = {};
      
      for (var doc in snapshot.docs) {
        final docData = doc.data();
        if (docData['enabled'] != false) { // Only include enabled intents
          data[doc.id] = {
            'description': docData['description'] ?? '',
            'response': docData['response'] ?? '',
          };
        }
      }
      
      return data;
    } catch (e) {
      print('Error fetching all college data: $e');
      return {};
    }
  }

  // Get recent conversation history for context
  Future<List<Map<String, dynamic>>> getConversationHistory(
    String userId,
    String sessionId,
    {int limit = 10}
  ) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc(sessionId)
          .collection('messages')
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .get();
      
      final List<Map<String, dynamic>> history = [];
      for (var doc in snapshot.docs.reversed) {
        final data = doc.data();
        history.add({
          'text': data['text'] ?? '',
          'isUser': data['isUser'] ?? false,
        });
      }
      
      return history;
    } catch (e) {
      print('Error fetching conversation history: $e');
      return [];
    }
  }

  // Fetch Gemini Config (API Key and Model) from app_configs
  Future<Map<String, String?>> getGeminiConfig() async {
    try {
      final doc = await _firestore.collection('configs').doc('app_configs').get();
      if (doc.exists) {
        final data = doc.data();
        return {
          'apiKey': data?['gemini_api_key'] as String?,
          'model': data?['model'] as String?,
        };
      }
    } catch (e) {
      print('Error fetching Gemini Config: $e');
    }
    return {'apiKey': null, 'model': null};
  }

  // Save user data to Firestore
  Future<void> saveUserData(User user) async {
    try {
      await _firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'email': user.email,
        'displayName': user.displayName,
        'photoURL': user.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      
      // Update lastLoginAt timestamp
      await _firestore.collection('users').doc(user.uid).update({
        'lastLoginAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error saving user data: $e');
    }
  }

  // Save message to current chat session
  Future<void> saveMessage(String userId, String sessionId, String text, bool isUser) async {
    try {
      final messageData = {
        'text': text,
        'isUser': isUser,
        'timestamp': FieldValue.serverTimestamp(),
      };
      
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc(sessionId)
          .collection('messages')
          .add(messageData);
      
      // Update session's updatedAt timestamp
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc(sessionId)
          .update({
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error saving message: $e');
    }
  }

  // Create or get current chat session
  Future<String> getOrCreateCurrentSession(String userId) async {
    try {
      // Check if there's a current session
      final sessionsQuery = await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .where('isCurrent', isEqualTo: true)
          .limit(1)
          .get();
      
      if (sessionsQuery.docs.isNotEmpty) {
        return sessionsQuery.docs.first.id;
      }
      
      // Create new session
      final sessionRef = _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc();
      
      await sessionRef.set({
        'title': 'New Chat',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isCurrent': true,
      });
      
      return sessionRef.id;
    } catch (e) {
      print('Error getting/creating session: $e');
      // Fallback: create a new session with timestamp
      final sessionRef = _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc();
      await sessionRef.set({
        'title': 'New Chat',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isCurrent': true,
      });
      return sessionRef.id;
    }
  }

  // Get chat history sessions
  Stream<QuerySnapshot> getChatSessions(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('chatSessions')
        .orderBy('updatedAt', descending: true)
        .snapshots();
  }

  // Get messages for a specific session
  Stream<QuerySnapshot> getSessionMessages(String userId, String sessionId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('chatSessions')
        .doc(sessionId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  // Update session title (use first user message)
  Future<void> updateSessionTitle(String userId, String sessionId, String title) async {
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc(sessionId)
          .update({
        'title': title,
      });
    } catch (e) {
      print('Error updating session title: $e');
    }
  }

  // Delete a chat session and all its messages
  Future<void> deleteChatSession(String userId, String sessionId) async {
    try {
      final messagesRef = _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc(sessionId)
          .collection('messages');
      final snapshot = await messagesRef.get();
      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      batch.delete(
        _firestore
            .collection('users')
            .doc(userId)
            .collection('chatSessions')
            .doc(sessionId),
      );
      await batch.commit();
    } catch (e) {
      print('Error deleting chat session: $e');
      rethrow;
    }
  }

  // Mark session as not current and create new current session
  Future<String> startNewSession(String userId) async {
    try {
      // Mark all current sessions as not current
      final currentSessions = await _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .where('isCurrent', isEqualTo: true)
          .get();
      
      for (var doc in currentSessions.docs) {
        await doc.reference.update({'isCurrent': false});
      }
      
      // Create new session
      final sessionRef = _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc();
      
      await sessionRef.set({
        'title': 'New Chat',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isCurrent': true,
      });
      
      return sessionRef.id;
    } catch (e) {
      print('Error starting new session: $e');
      final sessionRef = _firestore
          .collection('users')
          .doc(userId)
          .collection('chatSessions')
          .doc();
      await sessionRef.set({
        'title': 'New Chat',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isCurrent': true,
      });
      return sessionRef.id;
    }
  }
}
