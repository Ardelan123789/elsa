// WICHTIG: Diese Datei ist ein Platzhalter!
// Sie wird automatisch mit echten Werten überschrieben wenn du folgenden
// Befehl ausführst (Schritt 3 der Anleitung unten):
//
//   flutterfire configure
//
// Bis dahin startet die App nicht — das ist normal.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions sind für diese Plattform nicht konfiguriert. '
          'Führe "flutterfire configure" aus.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCLw-fIvHf_WnchwUcU0CTbVtIg-Lsor4Y',
    appId: '1:632836469386:android:e6de2b8c5c0830bf82b373',
    messagingSenderId: '632836469386',
    projectId: 'elsa-events',
    storageBucket: 'elsa-events.firebasestorage.app',
  );

  // ↓↓↓ Diese Werte werden durch "flutterfire configure" automatisch ersetzt ↓↓↓
}