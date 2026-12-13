import 'package:firebase_core/firebase_core.dart';

/// User-facing copy for Firebase Auth / Firestore / Storage failures.
String friendlyCloudError(Object error) {
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' || 'unauthorized' =>
        'You do not have permission for this action. '
            'Make sure you are signed in and security rules are deployed.',
      'unauthenticated' => 'Sign in again to continue.',
      'unavailable' => 'Cloud service is temporarily unavailable. Try again.',
      'resource-exhausted' => 'Too many requests. Try again in a moment.',
      'not-found' || 'object-not-found' =>
        'Cloud data was not found. It may already be deleted.',
      'canceled' => 'Request was canceled.',
      _ => error.message?.trim().isNotEmpty == true
          ? error.message!.trim()
          : 'Cloud request failed (${error.code}).',
    };
  }

  final raw = error.toString();
  return raw.replaceFirst('Exception: ', '');
}
