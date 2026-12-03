import 'dart:convert';

import 'package:core/core/services/supabase_client_gateway.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Protected device-local notes, separate from the journal and general backup.
/// Only an opaque reference is persisted with a recovery check-in.
class RecoveryNoteRepository {
  const RecoveryNoteRepository();
  static const _channel=MethodChannel('stk_haven/private_journal');
  static const _storage='recovery_notes';
  static const maxLength=500;
  static Future<void> _tail=Future.value();

  static String get scope {
    try {
      final id=CoreSupabaseClient.client.auth.currentUser?.id;
      return id==null?'local':'account:$id';
    } on StateError {
      return 'local';
    }
  }

  static void _requireScope(String expected) {
    if(scope!=expected)throw StateError('La cuenta cambió.');
  }

  Future<T> _serial<T>(Future<T> Function() op) {
    final result=_tail.then((_)=>op());
    _tail=result.then<void>((_) {},onError:(Object _,StackTrace __){});
    return result;
  }

  Future<List<Map<String,dynamic>>> _read() async {
    final raw=await _channel.invokeMethod<String>('read',{'storage':_storage});
    if(raw==null)throw StateError('No se pudo leer la nota.');
    final parsed=jsonDecode(raw);
    if(parsed is! List)throw const FormatException('Notas no válidas');
    return parsed.map((e)=>Map<String,dynamic>.from(e as Map)).toList();
  }

  Future<void> _write(List<Map<String,dynamic>> rows) async {
    final ok=await _channel.invokeMethod<bool>('write',{'storage':_storage,'data':jsonEncode(rows)});
    if(ok!=true)throw StateError('No se pudo guardar la nota.');
  }

  Future<String?> read(String id,String owner) => _serial(() async {
    _requireScope(owner);
    final rows=await _read();
    _requireScope(owner);
    for(final row in rows) {
      if(row['id']==id&&row['owner']==owner)return row['text'] as String?;
    }
    return null;
  });

  /// Write new text before linking the check-in; never overwrite the old note
  /// while the main record may still fail to save.
  Future<String> create(String text,String owner) => _serial(() async {
    _requireScope(owner);
    final value=text.trim();
    if(value.isEmpty||value.length>maxLength)throw ArgumentError('Nota no válida.');
    final rows=await _read();
    _requireScope(owner);
    final id=const Uuid().v4();
    await _write([...rows,{'id':id,'owner':owner,'text':value}]);
    return id;
  });

  Future<void> delete(String id,String owner) => _serial(() async {
    _requireScope(owner);
    final rows=await _read();
    _requireScope(owner);
    final kept=rows.where((r)=>r['id']!=id||r['owner']!=owner).toList();
    if(kept.length!=rows.length)await _write(kept);
  });
}

final recoveryNoteRepositoryProvider=Provider<RecoveryNoteRepository>((ref)=>const RecoveryNoteRepository());

final recoveryNoteScopeProvider=StreamProvider<String>((ref) async* {
  yield RecoveryNoteRepository.scope;
  try {
    await for(final _ in CoreSupabaseClient.client.auth.onAuthStateChange) {
      yield RecoveryNoteRepository.scope;
    }
  } on StateError {
    // Offline/bootstrap or tests: only the local device scope is available.
  }
});

final recoveryPrivateNoteProvider=FutureProvider.autoDispose.family<String?,String>((ref,id) async {
  final owner=ref.watch(recoveryNoteScopeProvider).asData?.value;
  if(owner==null||owner!=RecoveryNoteRepository.scope)return null;
  return ref.watch(recoveryNoteRepositoryProvider).read(id,owner);
});
