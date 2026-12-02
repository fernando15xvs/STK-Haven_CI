import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/core/services/core_preferences.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:test/test.dart';
import '../../../support/in_memory_core_preferences.dart';

void main(){
  setUp(()=>installMemoryPreferences());
  tearDown(()=>CorePreferences.installFactory(null));
  test('no auto-binding, explicit claim, cross-account denial and restored association',()async{
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
    expect(await DeviceDataOwnership.confirm('a',stillCurrent:()=>false),isFalse);
    expect(await DeviceDataOwnership.owner(),isNull);
    expect(await DeviceDataOwnership.confirm('a',stillCurrent:()=>true),isTrue);
    expect(await DeviceDataOwnership.canPublish('a'),isTrue);
    expect(await DeviceDataOwnership.canPublish('b'),isFalse);
    expect(await DeviceDataOwnership.confirm('b',stillCurrent:()=>true),isFalse);
    expect(await DeviceDataOwnership.owner(),'a');
    await DeviceDataOwnership.beginRestore();
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
    expect(await DeviceDataOwnership.confirm('b',stillCurrent:()=>true),isFalse);
    await DeviceDataOwnership.requireReview();
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
    expect(await DeviceDataOwnership.canPublish('b'),isFalse);
    await DeviceDataOwnership.markRestored('b');
    expect(await DeviceDataOwnership.canPublish('b'),isTrue);
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
  });
  test('recovery marker persists until password change or signout',()async{
    expect(await AuthRecoveryStore.read(),isNull);
    await AuthRecoveryStore.record('a');
    expect(await AuthRecoveryStore.read(),'a');
    await AuthRecoveryStore.record(null);
    expect(await AuthRecoveryStore.read(),isNull);
  });
  test('missing storage backend denies publication',()async{
    CorePreferences.installFactory(null);
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
  });
}
