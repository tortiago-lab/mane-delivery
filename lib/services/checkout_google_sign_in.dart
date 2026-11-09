import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Links a first Google login to the guest UID so existing profile/orders stay
/// owned by the same customer. Existing Google accounts use their own profile.
class CheckoutGoogleSignIn {
  CheckoutGoogleSignIn({FirebaseAuth? auth, bool? webSupported})
    : _auth = auth ?? FirebaseAuth.instance,
      _webSupported = webSupported ?? kIsWeb;

  final FirebaseAuth _auth;
  final bool _webSupported;
  bool _useExistingAccount = false;

  Future<void> signIn() async {
    if (!_webSupported) {
      throw FirebaseAuthException(code: 'operation-not-supported');
    }
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    final guest = _auth.currentUser;
    if (guest != null && guest.isAnonymous && !_useExistingAccount) {
      try {
        await guest.linkWithPopup(provider);
        return;
      } on FirebaseAuthException catch (error) {
        if (error.code != 'credential-already-in-use' &&
            error.code != 'email-already-in-use') {
          rethrow;
        }
        _useExistingAccount = true;
        final credential = error.credential;
        if (credential != null) {
          await _auth.signInWithCredential(credential);
          return;
        }
        // A fresh click is required for another popup (browser gesture policy).
        throw FirebaseAuthException(code: 'existing-account-retry');
      }
    }
    await _auth.signInWithPopup(provider);
  }
}
