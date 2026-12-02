import 'package:core/core/services/supabase_client_gateway.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:riverpod/riverpod.dart';

/// Redacted server snapshot, never a client-owned grant. SQL enforces writes
/// independently of this UX, including requests from older application builds.
class CloudBackupAllowance {
  final bool enforced,canUpload;
  final int? uploadLimit,uploadsUsed,maxPayloadBytes;
  final DateTime? periodEnd;
  const CloudBackupAllowance({required this.enforced,required this.canUpload,this.uploadLimit,this.uploadsUsed,this.maxPayloadBytes,this.periodEnd});
  factory CloudBackupAllowance.fromJson(Map<String,dynamic> value){
    final enforced=value['enforced'],allowed=value['can_upload'];
    if(enforced is! bool||allowed is! bool)throw const FormatException('Invalid backup policy');
    final limit=value['upload_limit'],used=value['uploads_used'],bytes=value['max_payload_bytes'];
    final end=DateTime.tryParse(value['period_end']?.toString()??'');
    if(enforced&&(allowed||limit!=null||used!=null||bytes!=null)){
      if(limit is! int||limit<0||used is! int||used<0||bytes is! int||bytes<=0||end==null||(allowed!=(used<limit)))throw const FormatException('Invalid backup allowance');
      return CloudBackupAllowance(enforced:true,canUpload:allowed,uploadLimit:limit,uploadsUsed:used,maxPayloadBytes:bytes,periodEnd:end);
    }
    return CloudBackupAllowance(enforced:enforced,canUpload:allowed);
  }
}

final cloudBackupAllowanceProvider=FutureProvider.autoDispose<CloudBackupAllowance?>((ref)async{
  final identity=ref.watch(appIdentityProvider.select((s)=>(s.signedIn,s.userId)));
  if(!identity.$1||identity.$2==null)return null;
  final value=await CoreSupabaseClient.client.rpc('stk_get_own_cloud_backup_policy');
  if(value is! Map)throw const FormatException('Invalid backup policy');
  return CloudBackupAllowance.fromJson(Map<String,dynamic>.from(value));
});
