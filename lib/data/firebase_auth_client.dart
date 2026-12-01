import 'package:firebase_auth/firebase_auth.dart';

import '../firebase_options.dart';
import '../models/email.dart';
import 'auth_client.dart';
import 'firebase_bootstrap.dart';
import 'session_exception.dart';

class FirebaseAuthClient implements AuthClient {
  FirebaseAuthClient({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Stream<AuthIdentity?> get authStateChanges {
    return _auth.authStateChanges().map(_mapUser);
  }

  @override
  AuthIdentity? get currentUser => _mapUser(_auth.currentUser);

  @override
  Future<AuthIdentity> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: normalizeEmail(email),
        password: password,
      );
      return _complete(credential.user);
    } on FirebaseAuthException catch (error) {
      throw mapAuthException(error);
    }
  }

  @override
  Future<AuthIdentity> createUserWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: normalizeEmail(email),
        password: password,
      );
      return _complete(credential.user);
    } on FirebaseAuthException catch (error) {
      throw mapAuthException(error);
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    final normalized = normalizeEmail(email);
    try {
      await _auth.setLanguageCode('es');
    } catch (_) {}
    final continueUrl = passwordResetContinueUrl(Uri.base);
    try {
      await _deliverReset(normalized, continueUrl);
    } on FirebaseAuthException catch (error) {
      if (continueUrl != null && error.code == 'unauthorized-continue-uri') {
        try {
          await _deliverReset(normalized, null);
          return;
        } on FirebaseAuthException catch (retry) {
          if (retry.code == 'user-not-found') return;
          throw mapAuthException(retry);
        }
      }
      if (error.code == 'user-not-found') return;
      throw mapAuthException(error);
    }
  }

  Future<void> _deliverReset(String email, String? continueUrl) {
    return _auth.sendPasswordResetEmail(
      email: email,
      actionCodeSettings: continueUrl == null
          ? null
          : ActionCodeSettings(url: continueUrl),
    );
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> waitForToken() async {
    try {
      await _auth.currentUser?.getIdToken();
    } catch (_) {}
  }

  AuthIdentity? _mapUser(User? user) {
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) return null;
    return AuthIdentity(uid: user.uid, email: email);
  }

  AuthIdentity _require(User? user) {
    final identity = _mapUser(user);
    if (identity == null) {
      throw const SessionException('No se pudo completar el acceso.');
    }
    return identity;
  }

  Future<AuthIdentity> _complete(User? user) async {
    final identity = _require(user);
    try {
      await user?.getIdToken();
    } catch (_) {}
    return identity;
  }
}

SessionException mapAuthException(FirebaseAuthException error) {
  switch (error.code) {
    case 'email-already-in-use':
      return const SessionException('Ese email ya tiene una cuenta.');
    case 'invalid-email':
      return const SessionException('El email no es válido.');
    case 'weak-password':
      return const SessionException(
        'La contraseña debe tener al menos 6 caracteres.',
      );
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return const SessionException('Email o contraseña incorrectos.');
    case 'too-many-requests':
      return const SessionException('Demasiados intentos. Probá más tarde.');
    case 'user-disabled':
      return const SessionException('Esa cuenta está deshabilitada.');
    case 'network-request-failed':
      return const SessionException('No hay conexión. Probá de nuevo.');
    default:
      return const SessionException('No se pudo completar el acceso.');
  }
}

/// Where Firebase can send the user after the hosted reset page.
///
/// The domain has to be authorized in Auth. Unknown hosts return null so the
/// mail still goes out without a continue link.
String? passwordResetContinueUrl(Uri base) {
  if (base.scheme != 'http' && base.scheme != 'https') return null;
  if (base.host.isEmpty || !_allowsPasswordResetHost(base.host)) return null;
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: '/ingresar',
  ).toString();
}

bool _allowsPasswordResetHost(String host) {
  if (host == customAppHost || host == 'localhost') return true;
  final projectId = DefaultFirebaseOptions.web.projectId;
  return host == '$projectId.web.app' || host == '$projectId.firebaseapp.com';
}
