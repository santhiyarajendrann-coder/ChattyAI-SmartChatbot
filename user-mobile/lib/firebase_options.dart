import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCU4WkYzQ1-NfwregZaTZ5ezFjrObgHIIc',
    appId: '1:454670244504:web:823d060c059a88f1bd0eed',
    messagingSenderId: '454670244504',
    projectId: 'studentchatbot-1aeb8',
    authDomain: 'studentchatbot-1aeb8.firebaseapp.com',
    storageBucket: 'studentchatbot-1aeb8.firebasestorage.app',
    measurementId: 'G-Q92KXJ1W51',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCncyzcMWNCgRuoSY2aEuUZRJZwWvHqIWI',
    appId: '1:454670244504:android:f28e21efb32ef0e7bd0eed',
    messagingSenderId: '454670244504',
    projectId: 'studentchatbot-1aeb8',
    storageBucket: 'studentchatbot-1aeb8.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyA9ogB2F5_zrIrS_Ji2IH1AfSqhZqirza8',
    appId: '1:454670244504:ios:78f76aea8c46eb40bd0eed',
    messagingSenderId: '454670244504',
    projectId: 'studentchatbot-1aeb8',
    storageBucket: 'studentchatbot-1aeb8.firebasestorage.app',
    iosClientId: '454670244504-qsojj1dhsp4l2fem0aqq2n7hnqef3jf1.apps.googleusercontent.com',
    iosBundleId: 'com.studentchatbot.userMobile',
  );

}