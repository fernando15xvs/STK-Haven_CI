import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/home/data/recovery_note_repository.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel=MethodChannel('stk_haven/private_journal');
  const repo=RecoveryNoteRepository();
  late String raw;
  late bool fail;
  setUp((){
    raw='[]';fail=false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,(call)async{
      expect(call.arguments['storage'],'recovery_notes');
      if(call.method=='read')return raw;
      if(call.method=='write'){
        if(fail)return false;
        raw=call.arguments['data'] as String;
        return true;
      }
      return null;
    });
  });
  tearDown(()=>TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,null));
  test('protected notes use isolated storage and opaque independent revisions',()async{
    final owner=RecoveryNoteRepository.scope;
    final a=await repo.create(' primera nota ',owner);
    final b=await repo.create('segunda nota',owner);
    expect(a,isNot(b));
    expect(await repo.read(a,owner),'primera nota');
    expect(await repo.read(b,owner),'segunda nota');
    await expectLater(repo.read(a,'account:other'),throwsStateError);
    await repo.delete(a,owner);
    expect(await repo.read(a,owner),isNull);
    expect(await repo.read(b,owner),'segunda nota');
    expect(jsonDecode(raw),hasLength(1));
  });
  test('failed write never removes previous note',()async{
    final owner=RecoveryNoteRepository.scope;
    final a=await repo.create('original',owner);
    fail=true;
    await expectLater(repo.create('replacement',owner),throwsStateError);
    expect(await repo.read(a,owner),'original');
    await expectLater(repo.create(List.filled(501,'x').join(),owner),throwsArgumentError);
  });
}
