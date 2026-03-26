import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  // For Firebase Auth, ensure your debug/release SHA-1 is added in Firebase Console
  // (Project settings → Your apps → Android → Add fingerprint).
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  // Get current user stream
  Stream<User?> get user => _auth.authStateChanges();

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Sign in with Google
  Future<UserCredential?> signInWithGoogle() async {
    try {
      // Trigger the authentication flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        print('Google Sign-In cancelled by user');
        return null; // User cancelled the sign-in
      }

      // Obtain the auth details from the request
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      // Check if idToken is available (required for Firebase Auth)
      if (googleAuth.idToken == null) {
        print('Error: Google Sign-In idToken is null. Make sure SHA fingerprints are added to Firebase Console.');
        throw Exception('Google Sign-In failed: idToken is null. Please check Firebase Console SHA fingerprints.');
      }

      // Create a new credential
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Once signed in, return the UserCredential
      final UserCredential userCredential = await _auth.signInWithCredential(credential);
      print('Google Sign-In successful: ${userCredential.user?.email}');
      return userCredential;
    } on FirebaseAuthException catch (e) {
      print('Firebase Auth Error: ${e.code} - ${e.message}');
      if (e.code == 'account-exists-with-different-credential') {
        throw Exception('An account already exists with a different sign-in method.');
      } else if (e.code == 'invalid-credential') {
        throw Exception('The credential is invalid. Please check Firebase Console SHA fingerprints.');
      }
      throw Exception('Sign-in failed: ${e.message}');
    } catch (e) {
      print('Error signing in with Google: $e');
      if (e.toString().contains('idToken') || e.toString().contains('SHA')) {
        throw Exception('Google Sign-In configuration error. Please add SHA fingerprints to Firebase Console.');
      }
      throw Exception('Sign-in failed: $e');
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (e) {
      print('Error signing out: $e');
    }
  }
}
