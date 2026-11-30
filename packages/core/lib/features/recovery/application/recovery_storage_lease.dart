import 'package:core/core/services/supabase_client_gateway.dart';
import 'package:hive/hive.dart';

/// Existing recovery and sleep boxes are device-local. This lease prevents
/// an editor opened under one session from committing after a session switch
/// or storage reopen. It does not claim ownership of legacy device records.
class RecoveryStorageLease {
  RecoveryStorageLease(Box<dynamic> box):_box=box,_owner=_currentOwner();
  final Box<dynamic> _box;
  final String? _owner;
  static String? _currentOwner(){
    try{return CoreSupabaseClient.client.auth.currentUser?.id;}
    on StateError{return null;} // Pure Dart tests / offline bootstrap.
  }
  bool matches(Box<dynamic> box)=>box.isOpen&&identical(_box,box)&&_owner==_currentOwner();
}
