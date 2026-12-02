import 'package:core/features/sync/application/cloud_backup_allowance_provider.dart';
import 'package:test/test.dart';
void main(){
  test('development, missing allowance and exhausted quotas have distinct meanings',(){
    expect(CloudBackupAllowance.fromJson({'enforced':false,'can_upload':true}).enforced,isFalse);
    expect(CloudBackupAllowance.fromJson({'enforced':true,'can_upload':false}).canUpload,isFalse);
    final used=CloudBackupAllowance.fromJson({'enforced':true,'can_upload':false,'upload_limit':1,'uploads_used':1,'max_payload_bytes':1000,'period_end':'2027-01-01T00:00:00Z'});
    expect(used.canUpload,isFalse);expect(used.uploadsUsed,1);
  });
  test('untrusted or incomplete server response cannot imply granted quota',(){
    expect(()=>CloudBackupAllowance.fromJson({'enforced':true,'can_upload':true}),throwsFormatException);
    expect(()=>CloudBackupAllowance.fromJson({'enforced':true,'can_upload':true,'upload_limit':0,'uploads_used':0,'max_payload_bytes':1000,'period_end':'2027-01-01T00:00:00Z'}),throwsFormatException);
  });
}
