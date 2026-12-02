enum HabitTaskType {
  checklist,
  readingTimer,
  studySession,
  reflection,
  custom,
}

enum HabitRecurrenceType {
  once,
  daily,
  weekly,
}

enum HabitTaskSource {
  user,
  plan,
  coach,
}

enum HabitTaskVisibility {
  private,
  shareable,
}

class HabitTask {
  final String id;
  final String title;
  final String category;
  final HabitTaskType type;
  final int targetMinutes;
  final double? targetQuantity;
  final String quantityUnit;
  final String group;
  final bool pinned;
  final HabitRecurrenceType recurrence;
  final Set<int> weekdays;
  final DateTime? scheduledAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final HabitTaskSource source;
  final HabitTaskVisibility visibility;
  final bool faithSpecific;
  final String reference;
  final String notes;
  final String sourceReference;
  final bool reminderEnabled;
  final int? reminderMinute;
  int get reminderMinuteOfDay => reminderMinute ?? (scheduledAt==null?540:scheduledAt!.toLocal().hour*60+scheduledAt!.toLocal().minute);
  final bool archived;
  /// Flexible weekly goal (distinct days), independent of fixed weekdays.
  final int? weeklyGoal;
  final DateTime? pausedUntil;
  final DateTime? pausedFrom;
  final List<HabitPauseInterval> pauseHistory;
  final List<HabitScheduleRevision> scheduleHistory;

  const HabitTask({
    required this.id,
    required this.title,
    this.category = 'General',
    this.type = HabitTaskType.checklist,
    this.targetMinutes = 0,
    this.targetQuantity, this.quantityUnit = '',
    this.group='',this.pinned=false,
    this.recurrence = HabitRecurrenceType.once,
    this.weekdays = const <int>{},
    this.scheduledAt,
    required this.createdAt,
    required this.updatedAt,
    this.source = HabitTaskSource.user,
    this.visibility = HabitTaskVisibility.private,
    this.faithSpecific = false,
    this.reference = '',
    this.notes = '',
    this.sourceReference = '',
    this.reminderEnabled = false,
    this.reminderMinute,
    this.archived = false,
    this.weeklyGoal,
    this.pausedUntil, this.pausedFrom, this.pauseHistory=const [],this.scheduleHistory=const [],
  });

  HabitTask copyWith({
    String? id,
    String? title,
    String? category,
    HabitTaskType? type,
    int? targetMinutes,
    String? group,bool? pinned,
    double? targetQuantity, bool clearTargetQuantity=false, String? quantityUnit,
    HabitRecurrenceType? recurrence,
    Set<int>? weekdays,
    DateTime? scheduledAt,
    bool clearScheduledAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    HabitTaskSource? source,
    HabitTaskVisibility? visibility,
    bool? faithSpecific,
    String? reference,
    String? notes,
    String? sourceReference,
    bool? reminderEnabled,
    int? reminderMinute,
    bool? archived,
    int? weeklyGoal, bool clearWeeklyGoal = false,
    DateTime? pausedUntil, DateTime? pausedFrom, bool clearPause = false,List<HabitPauseInterval>? pauseHistory,List<HabitScheduleRevision>? scheduleHistory,
  }) {
    return HabitTask(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      type: type ?? this.type,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      targetQuantity:clearTargetQuantity?null:targetQuantity??this.targetQuantity,
      quantityUnit:quantityUnit??this.quantityUnit,
      group:group??this.group,pinned:pinned??this.pinned,
      recurrence: recurrence ?? this.recurrence,
      weekdays: weekdays ?? this.weekdays,
      scheduledAt:
          clearScheduledAt ? null : (scheduledAt ?? this.scheduledAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      source: source ?? this.source,
      visibility: visibility ?? this.visibility,
      faithSpecific: faithSpecific ?? this.faithSpecific,
      reference: reference ?? this.reference,
      notes: notes ?? this.notes,
      sourceReference: sourceReference ?? this.sourceReference,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMinute:reminderMinute??this.reminderMinute??(scheduledAt==null&&clearScheduledAt?reminderMinuteOfDay:null),
      archived: archived ?? this.archived,
      weeklyGoal: clearWeeklyGoal ? null : weeklyGoal ?? this.weeklyGoal,
      pausedUntil: clearPause ? null : pausedUntil ?? this.pausedUntil,
      pausedFrom: clearPause ? null : pausedFrom ?? this.pausedFrom,
      pauseHistory:pauseHistory??this.pauseHistory,scheduleHistory:scheduleHistory??this.scheduleHistory,
    );
  }

  /// Record only effective schedule changes, not visual edits or reminders.
  HabitTask preservingScheduleOf(HabitTask previous,DateTime now){
    final changed=recurrence!=previous.recurrence||weeklyGoal!=previous.weeklyGoal||
      type!=previous.type||quantityUnit!=previous.quantityUnit||targetMinutes!=previous.targetMinutes||targetQuantity!=previous.targetQuantity||
      archived!=previous.archived||scheduledAt!=previous.scheduledAt||
      weekdays.length!=previous.weekdays.length||!weekdays.containsAll(previous.weekdays);
    if(!changed)return copyWith(scheduleHistory:previous.scheduleHistory);
    final until=HabitScheduleRevision.day(now);
    final old=[...previous.scheduleHistory];
    if(old.isEmpty||old.last.until.isBefore(until))old.add(HabitScheduleRevision.capture(previous,until));
    return copyWith(scheduleHistory:old);
  }
  HabitTask atDate(DateTime instant){
    final date=HabitScheduleRevision.day(instant);
    for(final version in scheduleHistory){
      if(date.isBefore(version.until))return version.apply(this);
    }
    return this;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'category': category,
        'type': type.name,
        'targetMinutes': targetMinutes,
        if(group.isNotEmpty)'group':group,
        if(pinned)'pinned':true,
        if(targetQuantity!=null)'targetQuantity':targetQuantity,
        if(quantityUnit.isNotEmpty)'quantityUnit':quantityUnit,
        'recurrence': recurrence.name,
        'weekdays': weekdays.toList()..sort(),
        'scheduledAt': scheduledAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'source': source.name,
        'visibility': visibility.name,
        'faithSpecific': faithSpecific,
        'reference': reference,
        'notes': notes,
        'sourceReference': sourceReference,
        'reminderEnabled': reminderEnabled,
        if(reminderMinute!=null)'reminderMinute':reminderMinute,
        'archived': archived,
        if (weeklyGoal != null) 'weeklyGoal': weeklyGoal,
        if (pausedUntil != null) 'pausedUntil': pausedUntil!.toIso8601String(),
        if (pausedFrom != null) 'pausedFrom': pausedFrom!.toIso8601String(),
        if(scheduleHistory.isNotEmpty)'scheduleHistory':scheduleHistory.map((r)=>r.toJson()).toList(),
        if(pauseHistory.isNotEmpty)'pauseHistory':pauseHistory.map((p)=>p.toJson()).toList(),
      };

  factory HabitTask.fromJson(Map<String, dynamic> json) {
    final createdAt =
        DateTime.tryParse('${json['createdAt']}') ?? DateTime.now();
    final updatedAt =
        DateTime.tryParse('${json['updatedAt']}') ?? createdAt;
    final rawTarget = (json['targetMinutes'] as num?)?.toInt() ?? 0;
    final rawCategory = '${json['category'] ?? 'General'}'.trim();

    return HabitTask(
      id: '${json['id'] ?? ''}'.trim(),
      title: '${json['title'] ?? ''}'.trim(),
      category: rawCategory.isEmpty ? 'General' : rawCategory,
      type: _enumByName(
            HabitTaskType.values,
            json['type']?.toString(),
          ) ??
          HabitTaskType.checklist,
      targetMinutes: rawTarget.clamp(0, 1440).toInt(),
      targetQuantity:(json['targetQuantity'] as num?)?.toDouble(),
      quantityUnit:'${json['quantityUnit']??''}',
      group:'${json['group']??''}',pinned:json['pinned']==true,
      recurrence: _enumByName(
            HabitRecurrenceType.values,
            json['recurrence']?.toString(),
          ) ??
          HabitRecurrenceType.once,
      weekdays: (json['weekdays'] as List? ?? const [])
          .map((value) => (value as num?)?.toInt())
          .whereType<int>()
          .where(
            (value) =>
                value >= DateTime.monday && value <= DateTime.sunday,
          )
          .toSet(),
      scheduledAt: json['scheduledAt'] == null
          ? null
          : DateTime.tryParse('${json['scheduledAt']}'),
      createdAt: createdAt,
      updatedAt: updatedAt,
      source: _enumByName(
            HabitTaskSource.values,
            json['source']?.toString(),
          ) ??
          HabitTaskSource.user,
      visibility: _enumByName(
            HabitTaskVisibility.values,
            json['visibility']?.toString(),
          ) ??
          HabitTaskVisibility.private,
      faithSpecific: json['faithSpecific'] as bool? ?? false,
      reference: '${json['reference'] ?? ''}',
      notes: '${json['notes'] ?? ''}',
      sourceReference: '${json['sourceReference'] ?? ''}',
      reminderEnabled: json['reminderEnabled'] as bool? ?? false,
      reminderMinute:(json['reminderMinute'] as num?)?.toInt().clamp(0,1439).toInt(),
      archived: json['archived'] as bool? ?? false,
      weeklyGoal: (json['weeklyGoal'] as num?)?.toInt().clamp(1, 7).toInt(),
      pausedUntil: DateTime.tryParse('${json['pausedUntil']}'),
      pausedFrom: DateTime.tryParse('${json['pausedFrom']}'),
      scheduleHistory:(json['scheduleHistory'] as List? ??const []).whereType<Map>().map((r)=>HabitScheduleRevision.fromJson(Map<String,dynamic>.from(r))).whereType<HabitScheduleRevision>().toList(),
      pauseHistory:(json['pauseHistory'] as List? ?? const []).whereType<Map>().map((p)=>HabitPauseInterval.fromJson(Map<String,dynamic>.from(p))).whereType<HabitPauseInterval>().toList(),
    );
  }
}

/// A compact schedule snapshot valid until a local calendar boundary.
/// Old data has no invented history; snapshots are created only on edits.
class HabitScheduleRevision {
  final DateTime until;
  final HabitRecurrenceType recurrence;
  final HabitTaskType? type;
  final String? quantityUnit;
  final Set<int> weekdays;
  final DateTime? scheduledAt;
  final int? weeklyGoal;
  final int targetMinutes;
  final double? targetQuantity;
  final bool archived;
  const HabitScheduleRevision({required this.until,required this.recurrence,required this.weekdays,this.type,this.quantityUnit,this.scheduledAt,this.weeklyGoal,required this.targetMinutes,this.targetQuantity,required this.archived});
  static DateTime day(DateTime value){final d=value.toLocal();return DateTime(d.year,d.month,d.day);}
  factory HabitScheduleRevision.capture(HabitTask t,DateTime until)=>HabitScheduleRevision(until:until,recurrence:t.recurrence,type:t.type,quantityUnit:t.quantityUnit,weekdays:Set.unmodifiable(t.weekdays),scheduledAt:t.scheduledAt,weeklyGoal:t.weeklyGoal,targetMinutes:t.targetMinutes,targetQuantity:t.targetQuantity,archived:t.archived);
  HabitTask apply(HabitTask t)=>t.copyWith(recurrence:recurrence,type:type,quantityUnit:quantityUnit,weekdays:weekdays,scheduledAt:scheduledAt,clearScheduledAt:scheduledAt==null,weeklyGoal:weeklyGoal,clearWeeklyGoal:weeklyGoal==null,targetMinutes:targetMinutes,targetQuantity:targetQuantity,clearTargetQuantity:targetQuantity==null,archived:archived,scheduleHistory:const []);
  Map<String,dynamic> toJson()=>{'until':until.toIso8601String(),'recurrence':recurrence.name,'type':type?.name,'quantityUnit':quantityUnit,'weekdays':weekdays.toList(),'scheduledAt':scheduledAt?.toIso8601String(),'weeklyGoal':weeklyGoal,'targetMinutes':targetMinutes,'targetQuantity':targetQuantity,'archived':archived};
  static HabitScheduleRevision? fromJson(Map<String,dynamic> json){
    final until=DateTime.tryParse('${json['until']}'),recurrence=_enumByName(HabitRecurrenceType.values,json['recurrence']?.toString());
    if(until==null||recurrence==null)return null;
    return HabitScheduleRevision(until:day(until),recurrence:recurrence,type:_enumByName(HabitTaskType.values,json['type']?.toString()),quantityUnit:json['quantityUnit'] as String?,weekdays:(json['weekdays'] as List? ??const []).whereType<int>().where((d)=>d>=1&&d<=7).toSet(),scheduledAt:DateTime.tryParse('${json['scheduledAt']}'),weeklyGoal:(json['weeklyGoal'] as num?)?.toInt().clamp(1,7).toInt(),targetMinutes:((json['targetMinutes'] as num?)?.toInt()??0).clamp(0,1440).toInt(),targetQuantity:(json['targetQuantity'] as num?)?.toDouble(),archived:json['archived']==true);
  }
}

class HabitPauseInterval {
  final DateTime from;
  final DateTime until;
  const HabitPauseInterval(this.from,this.until);
  Map<String,dynamic> toJson()=>{'from':from.toIso8601String(),'until':until.toIso8601String()};
  static HabitPauseInterval? fromJson(Map<String,dynamic> json){
    final from=DateTime.tryParse('${json['from']}'),until=DateTime.tryParse('${json['until']}');
    return from!=null&&until!=null&&until.isAfter(from)?HabitPauseInterval(from,until):null;
  }
}

enum HabitTaskCompletionStatus {
  completed,
  skipped,
}

class HabitTaskCompletion {
  final String id;
  final String taskId;
  final DateTime completedAt;
  final int minutesSpent;
  /// Snapshot on new records; null denotes historical records with old semantics.
  final int? targetMinutesAtRecord;
  final double? targetQuantityAtRecord;
  final String activityKind;
  final double? quantity;
  final String note;
  final HabitTaskCompletionStatus status;

  const HabitTaskCompletion({
    required this.id,
    required this.taskId,
    required this.completedAt,
    this.minutesSpent = 0,
    this.targetMinutesAtRecord,this.targetQuantityAtRecord,this.activityKind='',
    this.quantity,
    this.note = '',
    this.status = HabitTaskCompletionStatus.completed,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'taskId': taskId,
        'completedAt': completedAt.toIso8601String(),
        'minutesSpent': minutesSpent,
        if(targetMinutesAtRecord!=null)'targetMinutesAtRecord':targetMinutesAtRecord,
        if(targetQuantityAtRecord!=null)'targetQuantityAtRecord':targetQuantityAtRecord,
        if(activityKind.isNotEmpty)'activityKind':activityKind,
        if(quantity!=null)'quantity':quantity,
        'note': note,
        'status': status.name,
      };

  factory HabitTaskCompletion.fromJson(Map<String, dynamic> json) {
    final minutes = (json['minutesSpent'] as num?)?.toInt() ?? 0;
    return HabitTaskCompletion(
      id: '${json['id'] ?? ''}'.trim(),
      taskId: '${json['taskId'] ?? ''}'.trim(),
      completedAt:
          DateTime.tryParse('${json['completedAt']}') ?? DateTime.now(),
      minutesSpent: minutes.clamp(0, 1440).toInt(),
      targetMinutesAtRecord:(json['targetMinutesAtRecord'] as num?)?.toInt().clamp(0,1440).toInt(),
      targetQuantityAtRecord:(json['targetQuantityAtRecord'] as num?)?.toDouble(),
      activityKind:'${json['activityKind']??''}',
      quantity:(json['quantity'] as num?)?.toDouble(),
      note: '${json['note'] ?? ''}',
      status: _enumByName(
            HabitTaskCompletionStatus.values,
            json['status']?.toString(),
          ) ??
          HabitTaskCompletionStatus.completed,
    );
  }
}

T? _enumByName<T extends Enum>(List<T> values, String? name) {
  if (name == null) return null;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}
