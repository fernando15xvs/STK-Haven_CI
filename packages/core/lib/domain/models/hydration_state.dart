class HydrationState {
  final String dateString;
  final int waterMl;
  /// Subtotal, never a second independent daily counter.
  final int workoutMl;
  final List<String> registrationIds;
  final String? lastRegistrationId;
  final int lastRegistrationMl;
  final bool lastRegistrationDuringWorkout;

  const HydrationState({
    required this.dateString,
    this.waterMl = 0,
    this.workoutMl = 0,
    this.registrationIds = const [],
    this.lastRegistrationId,
    this.lastRegistrationMl=0,
    this.lastRegistrationDuringWorkout=false,
  });

  int get outsideWorkoutMl => waterMl - workoutMl;

  HydrationState copyWith({
    String? dateString,
    int? waterMl,
    int? workoutMl,
    List<String>? registrationIds,
    String? lastRegistrationId,
    int? lastRegistrationMl,
    bool? lastRegistrationDuringWorkout,
    bool clearLastRegistration=false,
  }) {
    final total = (waterMl ?? this.waterMl).clamp(0, 9999).toInt();
    return HydrationState(
      dateString: dateString ?? this.dateString,
      waterMl: total,
      workoutMl: (workoutMl ?? this.workoutMl).clamp(0, total).toInt(),
      registrationIds: registrationIds ?? this.registrationIds,
      lastRegistrationId:clearLastRegistration?null:lastRegistrationId??this.lastRegistrationId,
      lastRegistrationMl:clearLastRegistration?0:lastRegistrationMl??this.lastRegistrationMl,
      lastRegistrationDuringWorkout:clearLastRegistration?false:lastRegistrationDuringWorkout??this.lastRegistrationDuringWorkout,
    );
  }

  HydrationState register(int amountMl, {bool duringWorkout = false, String? registrationId}) {
    if(amountMl<=0)return this;
    if (registrationId != null && registrationIds.contains(registrationId)) return this;
    if (registrationId != null && registrationIds.length >= 1000) return this;
    final total = (waterMl + amountMl).clamp(0, 9999).toInt();
    final delta = total - waterMl;
    if (delta == 0) return this;
    return copyWith(waterMl: total,
      workoutMl: duringWorkout ? workoutMl + delta : workoutMl,
      clearLastRegistration:registrationId==null,
      lastRegistrationId:registrationId,lastRegistrationMl:delta,lastRegistrationDuringWorkout:duringWorkout,
      registrationIds: registrationId == null ? registrationIds :
        List.unmodifiable([...registrationIds, registrationId]));
  }

  /// Only the most recent identified addition may be undone. Retain its ID
  /// as a tombstone so retrying the original registration cannot restore it.
  bool get canUndoLast => lastRegistrationId!=null&&registrationIds.contains(lastRegistrationId)&&
      lastRegistrationMl>0&&lastRegistrationMl<=(lastRegistrationDuringWorkout?workoutMl:outsideWorkoutMl);
  HydrationState undoLast(String id){
    if(!canUndoLast||lastRegistrationId!=id)return this;
    return copyWith(waterMl:waterMl-lastRegistrationMl,
      workoutMl:workoutMl-(lastRegistrationDuringWorkout?lastRegistrationMl:0),clearLastRegistration:true);
  }

  Map<String, dynamic> toJson() => {
    'dateString': dateString, 'waterMl': waterMl, 'workoutMl': workoutMl,
    'registrationIds': registrationIds,
    'lastRegistrationId':lastRegistrationId,'lastRegistrationMl':lastRegistrationMl,
    'lastRegistrationDuringWorkout':lastRegistrationDuringWorkout,
  };

  factory HydrationState.fromJson(Map<String, dynamic> json) {
    final total = ((json['waterMl'] as num?)?.toInt() ?? 0).clamp(0, 9999).toInt();
    final ids = json['registrationIds'];
    return HydrationState(dateString: json['dateString'] as String, waterMl: total,
      workoutMl: ((json['workoutMl'] as num?)?.toInt() ?? 0).clamp(0, total).toInt(),
      lastRegistrationId:json['lastRegistrationId'] is String?json['lastRegistrationId'] as String:null,
      lastRegistrationMl:json['lastRegistrationMl'] is num?(json['lastRegistrationMl'] as num).toInt().clamp(0,total).toInt():0,
      lastRegistrationDuringWorkout:json['lastRegistrationDuringWorkout']==true,
      registrationIds: ids is List ? List.unmodifiable(ids.whereType<String>().take(1000)) : const []);
  }
}
