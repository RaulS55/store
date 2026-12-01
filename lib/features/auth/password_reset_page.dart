import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/session_exception.dart';
import '../../data/session_store.dart';
import '../../models/email.dart';
import '../../theme/tokens.dart';
import 'auth_layout.dart';
import 'invite_ref.dart';

String authReturnLocation(String path, {String? email, InviteRef? invite}) {
  final params = <String, String>{};
  if (invite != null) {
    params['companyId'] = invite.companyId;
    params['invitationId'] = invite.invitationId;
  }
  final normalized = normalizeEmail(email ?? '');
  if (isValidEmail(normalized)) params['email'] = normalized;
  return Uri(path: path, queryParameters: params).toString();
}

class PasswordResetPage extends StatefulWidget {
  const PasswordResetPage({super.key});

  @override
  State<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends State<PasswordResetPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  var _seeded = false;
  var _submitting = false;
  var _sent = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    final email = GoRouterState.of(context).uri.queryParameters['email'] ?? '';
    if (isValidEmail(email)) _email.text = normalizeEmail(email);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  InviteRef? get _invite => InviteRef.fromQuery(GoRouterState.of(context).uri);

  String? _emailValidator(String? value) {
    if (!isValidEmail(value ?? '')) return 'Ingresá un email válido.';
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _error = null;
      _submitting = true;
    });
    if (!(_form.currentState?.validate() ?? false)) {
      setState(() => _submitting = false);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await context.read<SessionStore>().sendPasswordResetEmail(_email.text);
      if (mounted) setState(() => _sent = true);
    } on SessionException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      } else {
        _submitting = false;
      }
    }
  }

  void _backToSignIn() {
    context.go(
      authReturnLocation('/ingresar', email: _email.text, invite: _invite),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.mutedText);
    return AuthLayout(
      title: _sent ? 'Revisá tu correo' : 'Recuperar contraseña',
      subtitle: _sent
          ? 'Si hay una cuenta con ese correo, te llega un enlace para elegir una contraseña nueva.'
          : 'Te enviamos un enlace para elegir una nueva.',
      child: _sent
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Puede tardar un minuto. Si no aparece, revisá el correo no deseado.',
                  style: muted,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _backToSignIn,
                  child: const Text('Volver a ingresar'),
                ),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submitting ? null : _submit(),
                    validator: _emailValidator,
                    decoration: const InputDecoration(
                      hintText: 'Correo',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.stockLow,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Enviando…' : 'Enviar enlace'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _submitting ? null : _backToSignIn,
                    child: const Text('Volver a ingresar'),
                  ),
                ],
              ),
            ),
    );
  }
}
