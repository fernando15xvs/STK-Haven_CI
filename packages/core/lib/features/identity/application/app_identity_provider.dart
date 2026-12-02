import 'package:core/core/services/core_preferences.dart';
import 'package:core/features/identity/domain/auth_form_validation.dart';
import 'package:core/core/services/supabase_client_gateway.dart';
import 'dart:async';

import 'package:core/domain/models/app_identity_state.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/identity/application/app_identity_rules.dart';
import 'package:riverpod/riverpod.dart';
import 'package:supabase/supabase.dart';

/// Recovery state survives a process restart; never store tokens/passwords.
abstract final class AuthRecoveryStore {
  static const key='stk_pending_auth_recovery_v1';
  static Future<void> _tail=Future<void>.value();
  static Future<void> record(String? userId){
    final result=_tail.then((_)async{
      final ok=await (await CorePreferences.getInstance()).setString(key,userId??'');
      if(!ok)throw StateError('Recovery state not saved');
    });
    _tail=result.then<void>((_) {},onError:(Object _,StackTrace __){});
    return result;
  }
  static Future<String?> read()async{
    await _tail;
    final value=(await CorePreferences.getInstance()).getString(key);
    return value==null||value.isEmpty?null:value;
  }
}

/// Early mobile bootstrap hands off a recovery event received before the UI.
final initialRecoveryUserIdProvider = Provider<String?>((ref) => null);

final appIdentityProvider =
    NotifierProvider<AppIdentityNotifier, AppIdentityState>(
  AppIdentityNotifier.new,
);

class AppIdentityNotifier extends Notifier<AppIdentityState> {
  StreamSubscription<AuthState>? _authSubscription;

  SupabaseClient get _client => CoreSupabaseClient.client;

  @override
  AppIdentityState build() {
    _authSubscription?.cancel();
    _authSubscription = _client.auth.onAuthStateChange.listen((event) {
      final recovery=event.event==AuthChangeEvent.passwordRecovery;
      if(recovery||event.event==AuthChangeEvent.signedOut)unawaited(AuthRecoveryStore.record(recovery?event.session?.user.id:null).catchError((Object _){}));
      _applyUser(event.session?.user,recovery:recovery);
    },onError:(Object _,StackTrace __){});
    ref.onDispose(() => _authSubscription?.cancel());

    final user=_client.auth.currentUser;
    final initial=_stateForUser(user);
    final recovery=ref.read(initialRecoveryUserIdProvider);
    return initial.copyWith(recoveryRequired:recovery!=null&&recovery==user?.id);
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    if (state.busy || state.recoveryRequired || state.signedIn) return false;
    state = state.copyWith(
      operation: AppIdentityOperation.signingIn,
      clearMessage: true,
      isError: false,
    );

    try {
      await _clearAnonymousSessionIfNeeded();
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (!_isPermanent(user)) {
        throw const AuthException('No se pudo iniciar sesión.');
      }

      state = _stateForUser(user).copyWith(
        message: 'Sesión iniciada.',
      );
      return true;
    } on AuthException catch (error) {
      _fail(_friendlyAuthMessage(error));
      return false;
    } catch (_) {
      _fail('No se pudo iniciar sesión. Verifica tu conexión.');
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? redirectTo,
  }) async {
    if (state.busy || state.recoveryRequired || state.signedIn) return false;
    state = state.copyWith(
      operation: AppIdentityOperation.signingUp,
      clearMessage: true,
      isError: false,
    );

    try {
      await _clearAnonymousSessionIfNeeded();
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo:redirectTo,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthException('No se pudo crear la cuenta.');
      }

      final permanentSession =
          response.session != null && _isPermanent(user);
      state = _stateForUser(
        permanentSession ? user : null,
      ).copyWith(
        email: user.email,
        message: permanentSession
            ? 'Cuenta creada y sesión iniciada.'
            : 'Revisa tu correo para confirmar el registro. '
                'Si ya tenías una cuenta, inicia sesión o recupera el acceso.',
      );
      return true;
    } on AuthException catch (error) {
      _fail(_friendlyAuthMessage(error));
      return false;
    } catch (_) {
      _fail('No se pudo crear la cuenta. Verifica tu conexión.');
      return false;
    }
  }

  Future<bool> requestPasswordRecovery({required String email,String? redirectTo})async{
    if(state.busy||state.recoveryRequired||state.signedIn||AuthFormValidation.email(email)!=null)return false;
    state=state.copyWith(operation:AppIdentityOperation.recoveringPassword,clearMessage:true,isError:false);
    try{await _client.auth.resetPasswordForEmail(AuthFormValidation.normalizeEmail(email),redirectTo:redirectTo);
      state=state.copyWith(operation:AppIdentityOperation.idle,message:'Si existe una cuenta, recibirás instrucciones para recuperar el acceso. Revisa también spam.');return true;
    }catch(_){_fail('No se pudo enviar el correo. Inténtalo más tarde.');return false;}
  }

  Future<bool> completePasswordRecovery(String password)async{
    final uid=state.userId;
    if(!state.recoveryRequired||state.busy||uid==null||_client.auth.currentUser?.id!=uid||AuthFormValidation.signUpPassword(password)!=null)return false;
    state=state.copyWith(operation:AppIdentityOperation.updatingPassword,clearMessage:true,isError:false);
    try{await _client.auth.updateUser(UserAttributes(password:password));
      await AuthRecoveryStore.record(null);
      if(!ref.mounted||_client.auth.currentUser?.id!=uid||state.userId!=uid)return false;
      state=_stateForUser(_client.auth.currentUser).copyWith(message:'Contraseña actualizada.');return true;
    }catch(_){if(ref.mounted&&state.userId==uid)_fail('No se pudo actualizar la contraseña. Solicita otro enlace si ha caducado.');return false;}
  }

  Future<void> signOut() async {
    if (state.busy) return;
    state = state.copyWith(
      operation: AppIdentityOperation.signingOut,
      clearMessage: true,
      isError: false,
    );
    try {
      await _client.auth.signOut();
      state = const AppIdentityState(
        message: 'Sesión cerrada.',
      );
    } catch (_) {
      _fail('No se pudo cerrar la sesión.');
    }
  }

  Future<bool> syncOwnProfile({
    String? displayName,
    required Set<UserCapability> capabilities,
  }) async {
    final user = _client.auth.currentUser;
    if (user==null||!_isPermanent(user)||state.recoveryRequired) {
      _fail('Se necesita una cuenta permanente.');
      return false;
    }
    if (state.busy) return false;

    state = state.copyWith(
      operation: AppIdentityOperation.syncingProfile,
      clearMessage: true,
      isError: false,
    );

    try {
      await _client.rpc(
        'stk_sync_own_profile',
        params: <String, dynamic>{
          'p_display_name': displayName?.trim(),
          'p_capabilities':
              AppIdentityRules.capabilityNames(capabilities),
        },
      );
      if(!ref.mounted||_client.auth.currentUser?.id!=user.id||state.recoveryRequired)return false;
      if(!await refreshOwnProfile())return false;
      if(!ref.mounted||_client.auth.currentUser?.id!=user.id)return false;
      state = state.copyWith(
        message: 'Perfil de cuenta sincronizado.',
        isError: false,
      );
      return true;
    } on PostgrestException {
      if(ref.mounted&&_client.auth.currentUser?.id==user.id)_fail('El perfil de cuenta todavía no está disponible.');
      return false;
    } catch (_) {
      if(ref.mounted&&_client.auth.currentUser?.id==user.id)_fail('No se pudo sincronizar el perfil de cuenta.');
      return false;
    }
  }

  Future<bool> refreshOwnProfile() async {
    final user = _client.auth.currentUser;
    if (user==null||!_isPermanent(user)||state.recoveryRequired) return false;

    state = state.copyWith(
      operation: AppIdentityOperation.refreshingProfile,
      clearMessage: true,
      isError: false,
    );

    try {
      final profile = await _client
          .from('stk_user_profiles')
          .select('display_name')
          .eq('user_id', user.id)
          .maybeSingle();
      final rows = await _client
          .from('stk_user_capabilities')
          .select('capability')
          .eq('user_id', user.id);

      if(!ref.mounted||_client.auth.currentUser?.id!=user.id||state.recoveryRequired)return false;
      state = state.copyWith(
        sessionKind: AppSessionKind.permanent,
        userId: user.id,
        email: user.email,
        operation: AppIdentityOperation.idle,
        remoteProfileAvailable: profile != null,
        displayName: profile?['display_name']?.toString(),
        clearDisplayName: profile?['display_name'] == null,
        remoteCapabilities:
            AppIdentityRules.parseCapabilityRows(rows),
        isError: false,
      );
      return true;
    } on PostgrestException {
      if(!ref.mounted||_client.auth.currentUser?.id!=user.id||state.recoveryRequired)return false;
      state = state.copyWith(
        operation: AppIdentityOperation.idle,
        remoteProfileAvailable: false,
        remoteCapabilities: const <UserCapability>{},
        clearDisplayName: true,
        isError: false,
      );
      return false;
    } catch (_) {
      if(!ref.mounted||_client.auth.currentUser?.id!=user.id||state.recoveryRequired)return false;
      state = state.copyWith(
        operation: AppIdentityOperation.idle,
        isError: false,
      );
      return false;
    }
  }

  Future<void> _clearAnonymousSessionIfNeeded() async {
    final current = _client.auth.currentUser;
    if (current != null && !_isPermanent(current)) {
      await _client.auth.signOut();
    }
  }

  void _applyUser(User? user,{bool recovery=false}) {
    final next = _stateForUser(user);
    final same=next.userId!=null&&next.userId==state.userId;
    final operation=state.operation;
    final authenticating=operation==AppIdentityOperation.signingIn||operation==AppIdentityOperation.signingUp||operation==AppIdentityOperation.signingOut;
    state = (same?state:next).copyWith(
      sessionKind:next.sessionKind,email:next.email,clearEmail:next.email==null,
      recoveryRequired:recovery||(same&&state.recoveryRequired),
      operation: same||authenticating?operation:AppIdentityOperation.idle,
      message:same||authenticating?state.message:null,
      isError:(same||authenticating)&&state.isError,
    );
  }

  AppIdentityState _stateForUser(User? user) {
    final kind = AppIdentityRules.classifySession(
      hasUser: user != null,
      email: user?.email,
    );
    return AppIdentityState(
      sessionKind: kind,
      userId: user?.id,
      email: kind == AppSessionKind.permanent ? user?.email : null,
    );
  }

  bool _isPermanent(User? user) {
    return AppIdentityRules.classifySession(
          hasUser: user != null,
          email: user?.email,
        ) ==
        AppSessionKind.permanent;
  }

  void _fail(String message) {
    state = state.copyWith(
      operation: AppIdentityOperation.idle,
      message: message,
      isError: true,
    );
  }

  String _friendlyAuthMessage(AuthException error) {
    final raw = error.message.toLowerCase();
    if (raw.contains('invalid login') || raw.contains('invalid credentials')) {
      return 'Correo o contraseña incorrectos.';
    }
    if (raw.contains('not confirmed') || raw.contains('email confirmation')) {
      return 'Confirma tu correo electrónico antes de iniciar sesión.';
    }
    if (raw.contains('rate limit') || raw.contains('too many') ||
        raw.contains('429')) {
      return 'Demasiados intentos. Inténtalo de nuevo más tarde.';
    }
    if (raw.contains('already registered') || raw.contains('already exists')) {
      return 'No fue posible completar el registro. '
          'Prueba iniciar sesión o recuperar el acceso.';
    }
    if (raw.contains('weak password') || raw.contains('password')) {
      return 'Esta contraseña no cumple la política de seguridad '
          'de la cuenta. Elige otra combinación.';
    }
    if (raw.contains('signup is disabled') || raw.contains('signups not allowed')) {
      return 'El registro no está disponible en este momento.';
    }
    return 'No pudimos completar la autenticación. Vuelve a intentarlo.';
  }
}
