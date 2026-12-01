import 'package:core/features/programs/application/program_catalog.dart';
import 'package:core/core/constants/preset_programs.dart';
import 'package:core/domain/models/preset_program.dart';
import 'package:core/domain/models/user_experience_profile.dart';

class OnboardingRecommendationService {
  const OnboardingRecommendationService._();

  static PresetProgram? recommend(UserExperienceProfile profile, {bool explicitlyRequested = false}) {
    // A declared minor or a person who chooses not to enter a birth date
    // can still train and build their own routines, but cannot receive an
    // automatically installed adult-oriented preset. Declared adulthood is
    // not backend verification for numeric nutrition.
    // Newly declared 15+ eligibility is distinct from optional demographics.
    // Legacy optional DOBs only count if consented; a stale unconsented
    // legacy backup must never auto-install an adult training preset.
    final declaredAge =
        profile.eligibilityBirthDate != null ||
            profile.optionalDemographicsConsented
        ? profile.ageAt(DateTime.now())
        : null;
    if(declaredAge==null || declaredAge<18)return null;
    if (!explicitlyRequested && (profile.planningPreference == PlanningPreference.selfDirected ||
        profile.trainingGoal == TrainingGoal.selfDirected)) {
      return null;
    }

    final days = profile.trainingDaysPerWeek;
    if (days == null || days < 1 || days > 7) return null;
    if (profile.trainingEnvironment == TrainingEnvironment.minimalEquipment) return null;
    if(profile.trainingEnvironment==TrainingEnvironment.homeWeights){
      final frequency=days.clamp(1,3).toInt();
      final candidate=_byId('prog_fullbody_${frequency}_home');
      return _fitsTime(candidate,profile)?candidate:null;
    }
    final beginner = profile.trainingExperience == null ||
        profile.trainingExperience == TrainingExperience.beginner;
    final general = profile.trainingGoal == TrainingGoal.activeLifestyle ||
        profile.trainingGoal == TrainingGoal.conditioning;
    if (days == 1) return _fitsTime(_byId('prog_fullbody_1'),profile)?_byId('prog_fullbody_1'):null;
    if (days == 2) return _fitsTime(_byId('prog_fullbody_2'),profile)?_byId('prog_fullbody_2'):_byId('prog_fullbody_2_compact');
    // Conservative frequency for beginners and shorter sessions: availability
    // is a ceiling, not a requirement to train every possible day.
    if (profile.sessionDuration == SessionDurationPreference.minutes30) {
      return _byId('prog_fullbody_2_compact');
    }
    if (beginner || general) return _fitsTime(_byId('prog_fullbody_3'),profile)?_byId('prog_fullbody_3'):_byId('prog_fullbody_2_compact');
    if (days == 3) return _fitsTime(_byId('prog_ppl_3'),profile)?_byId('prog_ppl_3'):_byId('prog_fullbody_3');
    if (days >= 6 && profile.trainingExperience == TrainingExperience.advanced &&
        profile.trainingGoal == TrainingGoal.hypertrophy &&
        _fitsTime(_byId('prog_ppl_6'),profile)) {
      return _byId('prog_ppl_6');
    }
    final upper=_byId('prog_upper_lower_4');
    return _fitsTime(upper,profile)?upper:_byId('prog_fullbody_2_compact');
  }

  static bool _fitsTime(PresetProgram p,UserExperienceProfile profile){
    final limit=switch(profile.sessionDuration){
      SessionDurationPreference.minutes30=>30,
      SessionDurationPreference.minutes45=>45,
      SessionDurationPreference.minutes60=>60,
      _=>120,
    };
    return ProgramCatalog.estimatedSessionMinutes(p)<=limit;
  }

  static PresetProgram _byId(String id) {
    return presetPrograms.firstWhere(
      (program) => program.id == id,
    );
  }
}
