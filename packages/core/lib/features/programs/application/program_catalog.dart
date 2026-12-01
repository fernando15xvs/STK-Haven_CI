import 'package:core/core/constants/preset_programs.dart';
import 'package:core/domain/models/preset_program.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/routine.dart';

enum ProgramFamily {
  fullBody('Full Body','Cuerpo completo'),
  upperLower('Upper / Lower','Torso y piernas'),
  ppl('Push Pull Legs','Empuje, tirón y piernas'),
  arnold('Arnold Split','Grupos musculares combinados'),
  bro('Bro Split','División por grupos musculares'),
  other('Otros','Programas personalizados');
  const ProgramFamily(this.label,this.description);
  final String label,description;
}

class ProgramCatalog {
  const ProgramCatalog._();
  static ProgramFamily familyOf(String? id) {
    if(id==null)return ProgramFamily.other;
    if(id.startsWith('prog_fullbody_'))return ProgramFamily.fullBody;
    if(id.startsWith('prog_upper_lower_'))return ProgramFamily.upperLower;
    if(id.startsWith('prog_ppl_'))return ProgramFamily.ppl;
    if(id.startsWith('prog_arnold_'))return ProgramFamily.arnold;
    if(id.startsWith('prog_bro_'))return ProgramFamily.bro;
    return ProgramFamily.other;
  }
  static bool isHome(PresetProgram p)=>p.id.endsWith('_home');
  static String equipmentLabel(PresetProgram p)=>isHome(p)?'Mancuernas y apoyo firme':'Gimnasio';
  /// Planning estimate: effective sets, rests, exercise setup and warm-up.
  /// Not a guarantee of real session duration.
  static int estimatedSessionMinutes(PresetProgram p) {
    var longest=0;
    for(final r in p.routines){
      var seconds=300;
      for(final e in r.exercises){
        final sides=e.exerciseId=='exv2_single_arm_db_row'?2:1;
        seconds+=60+e.targetSets*45*sides+(e.targetSets-1)*e.restSeconds;
      }
      if(seconds>longest)longest=seconds;
    }
    return (longest/60).ceil();
  }
  static List<PresetProgram> variants(ProgramFamily family) =>
    presetPrograms.where((p)=>familyOf(p.id)==family).toList()
      ..sort((a,b)=>a.daysPerWeek.compareTo(b.daysPerWeek));

  static List<Routine> visibleRoutines(List<Routine> routines,
      List<TrainingProgram> programs, TrainingProgram? active) {
    final byId={for(final r in routines)r.id:r};
    if(active!=null) return [
      for(final id in active.routineIds.toSet()) if(byId.containsKey(id))byId[id]!,
    ];
    final assigned=programs.where((p)=>!p.isTemplate).expand((p)=>p.routineIds).toSet();
    return routines.where((r)=>!assigned.contains(r.id)).toList();
  }

  static List<Routine> independentRoutines(List<Routine> routines,List<TrainingProgram> programs) =>
    visibleRoutines(routines,programs,null);
}
