import 'dart:io';
import 'package:core/domain/models/hydration_state.dart';
import 'package:core/domain/models/hydration_preferences.dart';
import 'package:core/domain/models/step_goal_preferences.dart';
import 'package:core/features/home/application/hydration_provider.dart';
import 'package:core/features/home/data/hydration_repository.dart';
import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

void main() {
  test('legacy total is preserved and gym intake is included exactly once', () {
    final old=HydrationState.fromJson({'dateString':'2026-11-29','waterMl':500});
    final first=old.register(2000,duringWorkout:true,registrationId:'gym');
    final duplicate=first.register(2000,duringWorkout:true,registrationId:'gym');
    expect(identical(first,duplicate),isTrue);
    expect(first.waterMl,2500);
    expect(first.workoutMl,2000);
    expect(first.outsideWorkoutMl,500);
    final restored=HydrationState.fromJson(first.toJson());
    expect(restored.registrationIds,['gym']);
    expect(restored.register(500,registrationId:'home').waterMl,3000);
    expect(restored.register(10000,duringWorkout:true).waterMl,9999);
  });
  test('undo is exact, persisted and does not allow duplicate replay',(){
    final old=HydrationState.fromJson({'dateString':'2026-11-29','waterMl':500});
    final gym=old.register(2000,duringWorkout:true,registrationId:'gym');
    final home=gym.register(750,registrationId:'home');
    expect(home.undoLast('gym'),same(home));
    final restored=HydrationState.fromJson(home.toJson());
    expect(restored.canUndoLast,isTrue);
    final undone=restored.undoLast('home');
    expect(undone.waterMl,2500);
    expect(undone.workoutMl,2000);
    expect(undone.canUndoLast,isFalse);
    expect(undone.register(750,registrationId:'home'),same(undone));
    expect(undone.undoLast('home'),same(undone));
    final gymUndone=gym.undoLast('gym');
    expect(gymUndone.waterMl,500);
    expect(gymUndone.workoutMl,0);
    expect(old.canUndoLast,isFalse);
    expect(old.register(-250),same(old));
  });
  test('legacy wellness preferences preserve custom targets and default bottle', () {
    final water=HydrationPreferences.fromJson({'targetMl':3200});
    final steps=StepGoalPreferences.fromJson({'targetSteps':10000});
    expect(water.targetMl,3200);
    expect(water.bottleMl,500);
    expect(water.usesStkReference,isFalse);
    expect(steps.usesStkReference,isFalse);
    expect(HydrationPreferences.fromJson(water.copyWith(bottleMl:750,usesStkReference:true).toJson()).bottleMl,750);
    expect(StepGoalPreferences.fromJson(steps.copyWith(usesStkReference:true).toJson()).usesStkReference,isTrue);
  });
  test('concurrent home and workout registrations share one persisted total', () async {
    final dir=await Directory.systemTemp.createTemp('stk_water');
    Hive.init(dir.path);
    final box=await Hive.openBox<dynamic>('hydration_shared_test');
    final repo=HydrationRepository(box);
    final container=ProviderContainer(overrides:[hydrationRepositoryProvider.overrideWithValue(repo)]);
    try {
      final notifier=container.read(hydrationProvider.notifier);
      await Future.wait([
        notifier.addWater(500,registrationId:'home'),
        notifier.addWater(2000,duringWorkout:true,registrationId:'gym'),
        notifier.addWater(2000,duringWorkout:true,registrationId:'gym'),
      ]);
      final state=container.read(hydrationProvider);
      expect(state.waterMl,2500);
      expect(state.workoutMl,2000);
      expect(repo.getHydrationForDate(state.dateString).outsideWorkoutMl,500);
      expect(repo.getHydrationForDate('1900-01-01').waterMl,0);
      expect(await notifier.undoLast('1900-01-01','gym'),isFalse);
      expect(await notifier.undoLast(state.dateString,'home'),isFalse);
      final results=await Future.wait([notifier.undoLast(state.dateString,'gym'),notifier.undoLast(state.dateString,'gym')]);
      expect(results,[true,false]);
      expect(repo.getHydrationForDate(state.dateString).waterMl,500);
      expect(container.read(hydrationProvider).workoutMl,0);
      await notifier.addWater(2000,duringWorkout:true,registrationId:'gym');
      expect(container.read(hydrationProvider).waterMl,500);
    } finally { container.dispose(); await Hive.close(); await dir.delete(recursive:true); }
  });
}
