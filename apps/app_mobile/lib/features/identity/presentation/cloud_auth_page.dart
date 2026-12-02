import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/features/identity/domain/auth_form_validation.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const mobileAuthRedirect='com.fernando.stkhaven://auth/callback';

enum CloudAuthMode { signIn, signUp }

/// Shared responsive entry for Android and iOS.
class CloudAuthPage extends ConsumerStatefulWidget {
  final CloudAuthMode initialMode;
  const CloudAuthPage({super.key, this.initialMode = CloudAuthMode.signIn,this.allowRegistration=true});
  final bool allowRegistration;

  @override
  ConsumerState<CloudAuthPage> createState() => _CloudAuthPageState();
}

class _CloudAuthPageState extends ConsumerState<CloudAuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late CloudAuthMode _mode = widget.allowRegistration?widget.initialMode:CloudAuthMode.signIn;
  bool _showPassword = false;
  bool _busy = false;
  bool _feedbackError = false;
  String? _feedback;

  bool get _signUp => _mode == CloudAuthMode.signUp;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _switch(CloudAuthMode mode,{bool afterSubmit=false}) {
    if ((!afterSubmit&&_busy) || _mode == mode) return;
    MobileKeyboard.dismiss();
    final email=_email.text;
    setState(() {
      _mode = mode;
      _showPassword = false;
      _feedback = null;
      _password.clear();
      _confirm.clear();
      _formKey.currentState?.reset();
      _email.text=email;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    MobileKeyboard.dismiss();
    try {
      final notifier = ref.read(appIdentityProvider.notifier);
      final email = AuthFormValidation.normalizeEmail(_email.text);
      if (_signUp) {
        await notifier.signUp(email: email, password: _password.text,redirectTo:mobileAuthRedirect);
      } else {
        await notifier.signIn(email: email, password: _password.text);
      }
      if (!mounted) return;
      final result = ref.read(appIdentityProvider);
      if (result.recoveryRequired) return;
      if (result.signedIn) {
        Navigator.of(context).pop(true);
        return;
      }
      if (_signUp && !result.isError) {
        _switch(CloudAuthMode.signIn,afterSubmit:true);
      }
      setState(() {
        _feedbackError = result.isError;
        _feedback = result.message ??
            (result.isError ? 'No se pudo completar la solicitud.'
                : 'Revisa tu correo antes de iniciar sesión.');
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedbackError = true;
          _feedback = 'No pudimos conectar. Comprueba internet e inténtalo otra vez.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recoverPassword() async {
    if (_busy) return;
    final emailError = AuthFormValidation.email(_email.text);
    if (emailError != null) {
      setState(() {
        _feedbackError = true;
        _feedback = emailError;
      });
      return;
    }
    MobileKeyboard.dismiss();
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final ok=await ref.read(appIdentityProvider.notifier).requestPasswordRecovery(email:_email.text,redirectTo:mobileAuthRedirect);
      if(!mounted)return;
      setState((){_feedbackError=!ok;_feedback=ref.read(appIdentityProvider).message??'No se pudo completar la solicitud.';});
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedbackError = true;
          _feedback = 'Sin conexión. Comprueba internet e inténtalo otra vez.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearFeedback(String _) {
    if (_feedback != null) setState(() => _feedback = null);
    if (_signUp) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final identity = ref.watch(appIdentityProvider);
    final busy = _busy || identity.busy;
    ref.listen(appIdentityProvider,(previous,next){
      if(previous?.signedIn==true||!next.signedIn||_busy)return;
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&ModalRoute.of(context)?.isCurrent==true)Navigator.of(context).pop(true);});
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tu cuenta STK Haven'),
        backgroundColor: colors.surface,
      ),
      body: SafeArea(bottom:false,child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:SingleChildScrollView(
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding:SecondaryScreenInsets.scrollPadding(context,AppUiTokens.of(context).pageInsets()),child:_form(context,busy),
      )))),
    );
  }

  Widget _form(BuildContext context, bool busy) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final criteria = AuthFormValidation.passwordCriteria(_password.text);
    final strength = criteria.where((passed) => passed).length;
    return PremiumCard(
      padding:AppUiTokens.of(context).compactCardInsets,
      child: Padding(
        padding: EdgeInsets.zero,
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_signUp ? 'Crea tu cuenta' : 'Bienvenido de nuevo',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(_signUp
                ? 'Empieza con un correo y una contraseña segura.'
                : 'Ingresa tus datos para continuar.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              if(widget.allowRegistration)Row(children: [
                Expanded(child: _modeButton(CloudAuthMode.signIn,
                    'Iniciar sesión', busy)),
                const SizedBox(width: 8),
                Expanded(child: _modeButton(CloudAuthMode.signUp,
                    'Registrarme', busy)),
              ]),
              const SizedBox(height: 22),
              TextFormField(
                controller: _email,
                enabled: !busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textCapitalization: TextCapitalization.none,
                textInputAction: TextInputAction.next,
                maxLength: 254,
                onChanged: _clearFeedback,
                validator: AuthFormValidation.email,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  hintText: 'nombre@correo.com',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                enabled: !busy,
                obscureText: !_showPassword,
                autofillHints: [_signUp
                  ? AutofillHints.newPassword : AutofillHints.password],
                textInputAction: _signUp
                  ? TextInputAction.next : TextInputAction.done,
                onFieldSubmitted: (_) { if (!_signUp) _submit(); },
                onChanged: _clearFeedback,
                validator: _signUp
                  ? AuthFormValidation.signUpPassword
                  : AuthFormValidation.signInPassword,
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _showPassword
                        ? 'Ocultar contraseña' : 'Mostrar contraseña',
                    onPressed: () => setState(
                        () => _showPassword = !_showPassword),
                    icon: Icon(_showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined),
                  ),
                ),
              ),
              if (_signUp) ...[
                const SizedBox(height: 12),
                Row(children: [
                  for (var i = 0; i < 4; i++) ...[
                    Expanded(child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: i < strength ? colors.primary
                            : colors.outlineVariant,
                      ),
                    )),
                    if (i < 3) const SizedBox(width: 5),
                  ],
                ]),
                const SizedBox(height: 8),
                Text('Seguridad: ' + (strength <= 1 ? 'Inicial'
                    : strength == 2 ? 'Media' : strength == 3
                    ? 'Buena' : 'Fuerte'),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text('Usa 10–72 caracteres, mayúsculas, minúsculas '
                    'y números. Un símbolo añade más seguridad.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirm,
                  enabled: !busy,
                  obscureText: !_showPassword,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  onChanged: _clearFeedback,
                  validator: (value) => AuthFormValidation.confirmPassword(
                    value, _password.text),
                  decoration: const InputDecoration(
                    labelText: 'Confirmar contraseña',
                    prefixIcon: Icon(Icons.verified_user_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              if (!_signUp) ...[
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: TextButton(
                  onPressed: busy ? null : _recoverPassword,
                  child: const Text('¿Olvidaste tu contraseña?'),
                )),
              ],
              if (_feedback != null) ...[
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: _feedbackError
                        ? colors.errorContainer : colors.primaryContainer,
                    ),
                    child: Row(children: [
                      Icon(_feedbackError ? Icons.error_outline
                          : Icons.mark_email_read_outlined,
                        color: _feedbackError
                            ? colors.onErrorContainer : colors.onPrimaryContainer),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_feedback!,
                        style: TextStyle(color: _feedbackError
                            ? colors.onErrorContainer
                            : colors.onPrimaryContainer))),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton(
                onPressed: busy ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: busy
                  ? const SizedBox(height: 22, width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_signUp ? 'Crear mi cuenta' : 'Entrar a STK Haven'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context, false),
                child: const Text('Continuar sin cuenta'),
              ),
              const SizedBox(height: 8),
              Text('Tu historial local no se sube automáticamente. '
                  'Puedes gestionar las copias desde Datos y sincronización.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(CloudAuthMode mode, String label, bool busy) {
    final selected = _mode == mode;
    return selected
      ? FilledButton.tonal(
          onPressed: busy ? null : () => _switch(mode),
          child: Text(label),)
      : OutlinedButton(
          onPressed: busy ? null : () => _switch(mode),
          child: Text(label),);
  }
}
