import 'nutrition_intelligence.dart';

/// Adult (19+) reference allocation, not a prescription. AMDR boundaries
/// describe broad population ranges; they are not sport-specific targets.
class MacroDistribution {
  const MacroDistribution(this.proteinG, this.carbsG, this.fatG);
  final int proteinG, carbsG, fatG;
  int get energy => 4 * proteinG + 4 * carbsG + 9 * fatG;

  static const proteinPercentLow = 10, proteinPercentHigh = 35;
  static const carbsPercentLow = 45, carbsPercentHigh = 65;
  static const fatPercentLow = 20, fatPercentHigh = 35;

  bool isValidFor(EnergyEstimate estimate, int ageYears) {
    // Bound raw values before multiplying, including corrupted legacy JSON.
    if (proteinG <= 0 || carbsG <= 0 || fatG <= 0 ||
        proteinG > 2500 || carbsG > 2500 || fatG > 1111) return false;
    final total = energy;
    return ageYears >= 19 && estimate.targetLow > 0 &&
        estimate.targetHigh >= estimate.targetLow && estimate.targetHigh <= 10000 &&
        proteinG > 0 && carbsG > 0 && fatG > 0 &&
        total >= estimate.targetLow && total <= estimate.targetHigh &&
        proteinG * 400 >= total * proteinPercentLow &&
        proteinG * 400 <= total * proteinPercentHigh &&
        carbsG * 400 >= total * carbsPercentLow &&
        carbsG * 400 <= total * carbsPercentHigh &&
        fatG * 900 >= total * fatPercentLow &&
        fatG * 900 <= total * fatPercentHigh;
  }

  /// Carbohydrates fill the remainder, with grams rounded once. Reject
  /// combinations whose actual rounded energy/ratios leave the valid range.
  static MacroDistribution? fromPercentages(EnergyEstimate estimate, int ageYears,
      {required int proteinPercent, required int fatPercent}) {
    final carbsPercent = 100 - proteinPercent - fatPercent;
    if (proteinPercent < proteinPercentLow || proteinPercent > proteinPercentHigh ||
        fatPercent < fatPercentLow || fatPercent > fatPercentHigh ||
        carbsPercent < carbsPercentLow || carbsPercent > carbsPercentHigh ||
        estimate.targetLow <= 0 || estimate.targetHigh > 10000 ||
        estimate.targetHigh < estimate.targetLow || ageYears < 19) return null;
    final kcal = estimate.targetMidpoint;
    final protein = (kcal * proteinPercent / 400).round();
    final fat = (kcal * fatPercent / 900).round();
    final carbs = ((kcal - protein * 4 - fat * 9) / 4).round();
    final result = MacroDistribution(protein, carbs, fat);
    return result.isValidFor(estimate, ageYears) ? result : null;
  }

  Map<String, int> toJson() => {'proteinG': proteinG, 'carbsG': carbsG, 'fatG': fatG};
  static MacroDistribution? read(Object? raw, EnergyEstimate estimate, int ageYears) {
    if (raw is! Map || raw['proteinG'] is! int || raw['carbsG'] is! int || raw['fatG'] is! int) return null;
    final result = MacroDistribution(raw['proteinG'] as int, raw['carbsG'] as int, raw['fatG'] as int);
    return result.isValidFor(estimate, ageYears) ? result : null;
  }
}
