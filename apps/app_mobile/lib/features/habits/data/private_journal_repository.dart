import 'dart:convert';
import 'package:core/domain/models/private_journal_entry.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
export 'package:core/domain/models/private_journal_entry.dart';

/// Native protected storage, deliberately outside STK's general backup.
class PrivateJournalRepository {
  static const _channel=MethodChannel('stk_haven/private_journal');
  static Future<void> _tail=Future.value();
  Future<T> _write<T>(Future<T> Function() op){
    final next=_tail.then((_)=>op());
    _tail=next.then<void>((_) {},onError:(Object _,StackTrace __){});
    return next;
  }
  Future<List<PrivateJournalEntry>> load()async{
    final raw=await _channel.invokeMethod<String>('read');
    final data=jsonDecode(raw??'[]');
    if(data is! List)throw const FormatException('Diario no válido');
    final rows=data.whereType<Map>().map((m)=>PrivateJournalEntry.fromJson(Map<String,dynamic>.from(m))).where((e)=>e.id.isNotEmpty).toList();
    rows.sort((a,b)=>a.pinned!=b.pinned?(a.pinned?-1:1):b.createdAt.compareTo(a.createdAt));
    return rows;
  }
  Future<void> _save(List<PrivateJournalEntry> rows)async{
    if(await _channel.invokeMethod<bool>('write',{'data':jsonEncode(rows.map((e)=>e.toJson()).toList())})!=true){
      throw StateError('No se pudo guardar el diario');
    }
  }
  Future<void> put(String text,{String kind='Nota',String? id,DateTime? createdAt,String? title,List<String>? tags,bool? pinned})=>_write(()async{
    if(text.trim().isEmpty)return;
    final key=id??const Uuid().v4();
    final rows=await load();
    final prior=rows.where((e)=>e.id==key).firstOrNull;
    await _save([PrivateJournalEntry(id:key,createdAt:createdAt??prior?.createdAt??DateTime.now(),kind:kind,text:text.trim(),title:title?.trim()??prior?.title??'',tags:tags==null?prior?.tags??const []:tags.map((t)=>t.trim()).where((t)=>t.isNotEmpty).toSet().toList(),pinned:pinned??prior?.pinned??false),...rows.where((e)=>e.id!=key)]);
  });
  Future<void> delete(String id)=>_write(()async=>_save((await load()).where((e)=>e.id!=id).toList()));
  /// Copy legacy sensitive entries before redacting the original note. If
  /// protected storage fails nothing is deleted. Stable IDs make retry safe.
  Future<void> migrateLegacy(HabitTaskRepository habits)async{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    await _write(()async{
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      final rows=habits.privateNotesForMigration();
      if(rows.isEmpty)return;
      final existing=await load();
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await _save(HabitTaskRepository.mergePrivateNotes(existing,rows));
      for(final c in rows){
        WorkoutOperationGuard.requireStorageEpoch(epoch);
        // Never overwrite a newer completion, or a note restored behind the dialog.
        await habits.redactPrivateNoteIfUnchanged(c,storageEpoch:epoch);
      }
    });
  }
}
