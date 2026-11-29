class HydrationState {
  final String dateString;
  final int waterMl;
  /// Subtotal, never a second independent daily counter.
  final int workoutMl;
  final List<String> registrationIds;

  const HydrationState({
    required this.dateString,
    this.waterMl = 0,
    this.workoutMl = 0,
    this.registrationIds = const [],
  });

  int get outsideWorkoutMl => waterMl - workoutMl;

  HydrationState copyWith({
    String? dateString,
    int? waterMl,
    int? workoutMl,
    List<String>? registrationIds,
  }) {
    final total = (waterMl ?? this.waterMl).clamp(0, 9999).toInt();
    return HydrationState(
      dateString: dateString ?? this.dateString,
      waterMl: total,
      workoutMl: (workoutMl ?? this.workoutMl).clamp(0, total).toInt(),
      registrationIds: registrationIds ?? this.registrationIds,
    );
  }

  HydrationState register(int amountMl, {bool duringWorkout = false, String? registrationId}) {
    if (registrationId != null && registrationIds.contains(registrationId)) return this;
    if (registrationId != null && registrationIds.length >= 1000) return this;
    final total = (waterMl + amountMl).clamp(0, 9999).toInt();
    final delta = total - waterMl;
    if (delta == 0) return this;
    return copyWith(waterMl: total,
      workoutMl: duringWorkout ? workoutMl + delta : workoutMl,
      registrationIds: registrationId == null ? registrationIds :
        List.unmodifiable([...registrationIds, registrationId]));
  }

  Map<String, dynamic> toJson() => {
    'dateString': dateString, 'waterMl': waterMl, 'workoutMl': workoutMl,
    'registrationIds': registrationIds,
  };

  factory HydrationState.fromJson(Map<String, dynamic> json) {
    final total = ((json['waterMl'] as num?)?.toInt() ?? 0).clamp(0, 9999).toInt();
    final ids = json['registrationIds'];
    return HydrationState(dateString: json['dateString'] as String, waterMl: total,
      workoutMl: ((json['workoutMl'] as num?)?.toInt() ?? 0).clamp(0, total).toInt(),
      registrationIds: ids is List ? List.unmodifiable(ids.whereType<String>().take(1000)) : const []);
  }
}
