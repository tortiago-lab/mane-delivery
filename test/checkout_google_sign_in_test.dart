import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/checkout_google_sign_in.dart';

class _Credential extends Fake implements UserCredential {}

class _Guest extends Fake implements User {
  FirebaseAuthException? failure;
  int links = 0;
  @override
  bool get isAnonymous => true;
  @override
  String get uid => 'guest-existing-uid';
  @override
  Future<UserCredential> linkWithPopup(AuthProvider provider) async {
    links++;
    if (failure != null) throw failure!;
    return _Credential();
  }
}

class _Auth extends Fake implements FirebaseAuth {
  User? guest;
  int popups = 0, credentials = 0;
  FirebaseAuthException? credentialFailure;
  @override
  User? get currentUser => guest;
  @override
  Future<UserCredential> signInWithPopup(AuthProvider provider) async {
    popups++;
    return _Credential();
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    credentials++;
    if (credentialFailure != null) throw credentialFailure!;
    return _Credential();
  }
}

void main() {
  test(
    'first Google sign-in links the existing guest instead of replacing its UID',
    () async {
      final guest = _Guest();
      final auth = _Auth()..guest = guest;
      await CheckoutGoogleSignIn(auth: auth, webSupported: true).signIn();
      expect(guest.links, 1);
      expect(auth.popups, 0);
      expect(auth.credentials, 0);
      expect(auth.currentUser?.uid, 'guest-existing-uid');
    },
  );
  test(
    'already registered Google credential signs into its existing account',
    () async {
      final guest = _Guest()
        ..failure = FirebaseAuthException(
          code: 'credential-already-in-use',
          credential: GoogleAuthProvider.credential(
            accessToken: 'synthetic-test-only',
          ),
        );
      final auth = _Auth()..guest = guest;
      await CheckoutGoogleSignIn(auth: auth, webSupported: true).signIn();
      expect(auth.credentials, 1);
      expect(auth.popups, 0);
    },
  );
  test(
    'missing collision credential requires a fresh click before the next popup',
    () async {
      final guest = _Guest()
        ..failure = FirebaseAuthException(code: 'credential-already-in-use');
      final auth = _Auth()..guest = guest;
      final service = CheckoutGoogleSignIn(auth: auth, webSupported: true);
      await expectLater(
        service.signIn(),
        throwsA(
          isA<FirebaseAuthException>().having(
            (e) => e.code,
            'code',
            'existing-account-retry',
          ),
        ),
      );
      expect(auth.popups, 0);
      await service.signIn();
      expect(auth.popups, 1);
      expect(guest.links, 1);
    },
  );
  test(
    'cancelling Google does not silently replace the guest account',
    () async {
      final guest = _Guest()
        ..failure = FirebaseAuthException(code: 'popup-closed-by-user');
      final auth = _Auth()..guest = guest;
      await expectLater(
        CheckoutGoogleSignIn(auth: auth, webSupported: true).signIn(),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(auth.popups, 0);
      expect(auth.credentials, 0);
    },
  );
  test('email-already-in-use also opens the existing Google account', () async {
    final guest = _Guest()
      ..failure = FirebaseAuthException(
        code: 'email-already-in-use',
        credential: GoogleAuthProvider.credential(
          accessToken: 'synthetic-test-only',
        ),
      );
    final auth = _Auth()..guest = guest;
    await CheckoutGoogleSignIn(auth: auth, webSupported: true).signIn();
    expect(auth.credentials, 1);
    expect(auth.popups, 0);
  });
  test(
    'a failed recovered credential retries a fresh sign-in instead of linking again',
    () async {
      final guest = _Guest()
        ..failure = FirebaseAuthException(
          code: 'email-already-in-use',
          credential: GoogleAuthProvider.credential(
            accessToken: 'synthetic-test-only',
          ),
        );
      final auth = _Auth()
        ..guest = guest
        ..credentialFailure = FirebaseAuthException(code: 'invalid-credential');
      final service = CheckoutGoogleSignIn(auth: auth, webSupported: true);
      await expectLater(
        service.signIn(),
        throwsA(isA<FirebaseAuthException>()),
      );
      await service.signIn();
      expect(guest.links, 1);
      expect(auth.popups, 1);
    },
  );
}
