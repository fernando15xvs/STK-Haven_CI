import 'package:core/core/services/core_preferences.dart';

/// Device-local association, never part of a backup or a subscription grant.
/// It prevents accidental publication of a retained local history under
/// another account. It is not a multi-user storage partition or server ACL.
abstract final class DeviceDataOwnership {
  static const key='stk_device_data_owner_v1';
  static const pendingRestore='!pending_restore';
  static Future<void> _tail = Future.value();
  static Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }
  static Future<String?> owner() async {
    final value=(await CorePreferences.getInstance()).getString(key);
    return value==null||value.isEmpty?null:value;
  }
  static bool mayPublish(String? owner,String? userId)=>
    userId!=null&&userId.isNotEmpty&&owner==userId;
  static Future<bool> canPublish(String? userId) async {
    try{return mayPublish(await owner(),userId);}catch(_){return false;}
  }
  static Future<bool> confirm(String userId,{required bool Function() stillCurrent}) => _serialize(() async {
    final store=await CorePreferences.getInstance();
    final existing=store.getString(key);
    if(userId.isEmpty||!stillCurrent()||(existing!=null&&existing.isNotEmpty&&existing!=userId))return false;
    if (!await store.setString(key, userId)) return false;
    if (stillCurrent()) return true;
    // The account changed during the write: undo an unconfirmed new claim.
    if (existing != userId) {
      if (!await store.setString(key, existing ?? '')) {
        throw StateError('No se pudo revertir la asociación local.');
      }
    }
    return false;
  });
  /// Lock publication while a restore/import is in progress or its result is uncertain.
  static Future<void> beginRestore() => _serialize(() async {
    if(!await (await CorePreferences.getInstance()).setString(key,pendingRestore))throw StateError('No se pudo proteger la asociación local.');
  });
  /// After a successful local import/replacement, require explicit review.
  static Future<void> requireReview() => _serialize(() async {
    if(!await (await CorePreferences.getInstance()).setString(key,''))throw StateError('No se pudo proteger la asociación local.');
  });
  /// Called only after a verified cloud restore. No local dataset is erased here.
  static Future<void> markRestored(String userId) => _serialize(() async {
    if(userId.isEmpty||!await (await CorePreferences.getInstance()).setString(key,userId))throw StateError('No se pudo asociar la copia restaurada.');
  });
}
