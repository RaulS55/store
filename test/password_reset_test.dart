import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/firebase_auth_client.dart';
import 'package:store_app/data/session_exception.dart';
import 'package:store_app/data/session_store.dart';
import 'package:store_app/features/auth/password_reset_page.dart';
import 'package:store_app/features/auth/sign_in_page.dart';
import 'package:store_app/theme/app_theme.dart';

import 'fakes/fake_auth_client.dart';
import 'fakes/session_harness.dart';

void main() {
  test('password reset emails the address and stays signed out', () async {
    final auth = FakeAuthClient();
    final session = createSessionStore(auth: auth);
    addTearDown(session.dispose);

    await session.sendPasswordResetEmail(' Owner@Moda.Stock ');

    expect(auth.resetEmails, ['owner@moda.stock']);
    expect(session.hasIdentity, isFalse);
    expect(session.isSignedIn, isFalse);
  });

  test('password reset rejects a bad email before sending', () async {
    final auth = FakeAuthClient();
    final session = createSessionStore(auth: auth);
    addTearDown(session.dispose);

    await expectLater(
      session.sendPasswordResetEmail('no'),
      throwsA(
        isA<SessionException>().having(
          (error) => error.message,
          'message',
          'Ingresá un email válido.',
        ),
      ),
    );
    expect(auth.resetEmails, isEmpty);
  });

  test(
    'password reset shows the auth error and hides other failures',
    () async {
      final auth = FakeAuthClient();
      final session = createSessionStore(auth: auth);
      addTearDown(session.dispose);

      auth.resetFailure = const SessionException(
        'Demasiados intentos. Probá más tarde.',
      );
      await expectLater(
        session.sendPasswordResetEmail('owner@moda.stock'),
        throwsA(
          isA<SessionException>().having(
            (error) => error.message,
            'message',
            'Demasiados intentos. Probá más tarde.',
          ),
        ),
      );

      auth.resetFailure = StateError('socket');
      await expectLater(
        session.sendPasswordResetEmail('owner@moda.stock'),
        throwsA(
          isA<SessionException>().having(
            (error) => error.message,
            'message',
            'No se pudo enviar el correo. Probá de nuevo.',
          ),
        ),
      );
      expect(auth.resetEmails, isEmpty);
    },
  );

  test('continue url stays on hosts Firebase Auth already allows', () {
    expect(
      passwordResetContinueUrl(
        Uri.parse('https://app.modastore.org/catalogo/c1'),
      ),
      'https://app.modastore.org/ingresar',
    );
    expect(
      passwordResetContinueUrl(
        Uri.parse('https://stockapp-9c34c.web.app/recuperar?email=a'),
      ),
      'https://stockapp-9c34c.web.app/ingresar',
    );
    expect(
      passwordResetContinueUrl(
        Uri.parse('https://stockapp-9c34c.firebaseapp.com/'),
      ),
      'https://stockapp-9c34c.firebaseapp.com/ingresar',
    );
    expect(
      passwordResetContinueUrl(Uri.parse('http://localhost:1234/recuperar')),
      'http://localhost:1234/ingresar',
    );
    expect(
      passwordResetContinueUrl(Uri.parse('https://evil.test/ingresar')),
      isNull,
    );
  });

  testWidgets('forgot password sends the link and returns with the email', (
    tester,
  ) async {
    final auth = FakeAuthClient();
    final session = createSessionStore(auth: auth);
    addTearDown(session.dispose);

    await tester.pumpWidget(_authApp(session));
    await tester.pumpAndSettle();

    expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'owner@moda.stock');
    await tester.tap(find.text('¿Olvidaste tu contraseña?'));
    await tester.pumpAndSettle();

    expect(find.text('Recuperar contraseña'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller?.text,
      'owner@moda.stock',
    );

    await tester.tap(find.text('Enviar enlace'));
    await tester.pumpAndSettle();

    expect(auth.resetEmails, ['owner@moda.stock']);
    expect(find.text('Revisá tu correo'), findsOneWidget);
    expect(session.isSignedIn, isFalse);

    await tester.tap(find.text('Volver a ingresar'));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller?.text,
      'owner@moda.stock',
    );
  });

  testWidgets('an unknown address still gets the same confirmation', (
    tester,
  ) async {
    final auth = FakeAuthClient();
    final session = createSessionStore(auth: auth);
    addTearDown(session.dispose);

    await tester.pumpWidget(_authApp(session, location: '/recuperar'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'nadie@moda.stock');
    await tester.tap(find.text('Enviar enlace'));
    await tester.pumpAndSettle();

    expect(find.text('Revisá tu correo'), findsOneWidget);
    expect(auth.resetEmails, ['nadie@moda.stock']);
    expect(find.text('Ingresá un email válido.'), findsNothing);
  });
}

Widget _authApp(SessionStore session, {String location = '/ingresar'}) {
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/ingresar',
        builder: (context, state) => const SignInPage(),
      ),
      GoRoute(
        path: '/recuperar',
        builder: (context, state) => const PasswordResetPage(),
      ),
    ],
  );
  return ChangeNotifierProvider.value(
    value: session,
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
}
