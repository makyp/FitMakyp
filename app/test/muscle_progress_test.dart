import 'package:fitmakyp/core/data/seed_exercises.dart';
import 'package:fitmakyp/core/models/exercise.dart';
import 'package:fitmakyp/core/models/session.dart';
import 'package:fitmakyp/features/evolution/domain/muscle_map.dart';
import 'package:fitmakyp/features/evolution/domain/muscle_progress.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutSession _session(String id, DateTime at, String exerciseId, {required int sets, required int reps, double? kg}) {
  final ex = seedExercises.firstWhere((e) => e.id == exerciseId);
  return WorkoutSession(
    id: id,
    planId: 'p',
    dayId: 'd',
    dayTitle: 'Día',
    startedAt: at,
    finishedAt: at.add(const Duration(minutes: 40)),
    status: SessionStatus.completed,
    exercises: [
      SessionExercise(
        workoutExerciseId: 'w',
        exerciseId: exerciseId,
        name: ex.name,
        plannedSets: sets,
        target: SetTarget.reps(reps),
        restSeconds: 60,
        sets: [
          for (var i = 1; i <= sets; i++)
            ExerciseSetLog(setNumber: i, result: SetResult.completed, repsDone: reps, weightKg: kg, finishedAt: at),
        ],
      ),
    ],
  );
}

void main() {
  Exercise? byId(String id) => seedExercises.where((e) => e.id == id).firstOrNull;
  final now = DateTime(2026, 12, 11);
  final squat = seedExercises.firstWhere((e) => e.id == 'sentadilla_mancuernas');

  test('la intensidad sube con el peso y, sin peso, con la dificultad', () {
    expect(setIntensity(10, Difficulty.principiante), 2);
    expect(setIntensity(null, Difficulty.principiante), 1);
    expect(setIntensity(null, Difficulty.avanzado), greaterThan(setIntensity(null, Difficulty.intermedio)));
  });

  test('subir el peso con las mismas series se ve como subida', () {
    final sessions = [
      _session('a', now.subtract(const Duration(days: 40)), squat.id, sets: 3, reps: 12, kg: 6),
      _session('b', now.subtract(const Duration(days: 5)), squat.id, sets: 3, reps: 12, kg: 12),
    ];
    final p = progressMap(sessions, byId, TrainingPeriod.mes, now).of(squat.primaryMuscle)!;
    // 3×12×1,6 = 57,6 antes; 3×12×2,2 = 79,2 ahora → +37,5 %
    expect(p.percent, closeTo(37.5, 0.5));
    expect(p.tier, ProgressTier.granSubida);
    expect(p.intensityNow, greaterThan(p.intensityBefore));
  });

  test('entrenar menos se ve como bajada; sin periodo anterior es "nuevo"; sin entrenar ahora es "en pausa"', () {
    final less = [
      _session('a', now.subtract(const Duration(days: 40)), squat.id, sets: 4, reps: 12, kg: 8),
      _session('b', now.subtract(const Duration(days: 3)), squat.id, sets: 2, reps: 12, kg: 8),
    ];
    expect(progressMap(less, byId, TrainingPeriod.mes, now).of(squat.primaryMuscle)!.tier, ProgressTier.bajando);
    final fresh = [_session('b', now.subtract(const Duration(days: 3)), squat.id, sets: 2, reps: 12)];
    expect(progressMap(fresh, byId, TrainingPeriod.mes, now).of(squat.primaryMuscle)!.tier, ProgressTier.nuevo);
    final paused = [_session('a', now.subtract(const Duration(days: 40)), squat.id, sets: 2, reps: 12)];
    expect(progressMap(paused, byId, TrainingPeriod.mes, now).of(squat.primaryMuscle)!.tier, ProgressTier.pausa);
  });

  test('"Todo" compara tus primeras semanas con las últimas', () {
    final sessions = [
      for (var d = 90; d >= 0; d -= 3)
        _session('s$d', now.subtract(Duration(days: d)), squat.id, sets: 3, reps: 12, kg: d > 60 ? 4 : 8),
    ];
    final map = progressMap(sessions, byId, TrainingPeriod.todo, now);
    expect(map.of(squat.primaryMuscle)!.percent, greaterThan(10));
    expect(map.beforeLabel, contains('primeras'));
  });
}
