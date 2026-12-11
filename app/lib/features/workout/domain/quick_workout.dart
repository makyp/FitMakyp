import '../../../core/models/exercise.dart';
import '../../../core/models/plan.dart';

/// Cuánto tiempo hay para entrenar hoy. Lógica pura: no toca el plan guardado,
/// solo crea una copia del día para esta sesión.
enum WorkoutLength {
  completa('Rutina completa', 'Todo lo del día, como está en tu rutina.', '💪'),
  rapida('Rutina rápida', 'Los ejercicios principales, una serie menos y descansos más cortos.', '⚡'),
  expres('Exprés', 'Lo esencial en unos 15 minutos: 2 series de cada uno y descansos cortos.', '⏱️');

  const WorkoutLength(this.label, this.detail, this.emoji);
  final String label;
  final String detail;
  final String emoji;
}

/// Segundos aproximados de un ejercicio (trabajo + descansos entre series + cambio).
int exerciseSeconds(WorkoutExercise e, int defaultRest) {
  final t = e.target;
  final work = (t.isTime ? t.min : 40) * (t.perSide ? 2 : 1);
  final rest = e.restSeconds ?? defaultRest;
  return e.sets * work + (e.sets - 1) * rest + 30;
}

/// Minutos aproximados del día (sin calentamiento ni estiramientos).
int dayMinutes(WorkoutDay day, int defaultRest) {
  final s = day.activeExercises.fold<int>(0, (a, e) => a + exerciseSeconds(e, defaultRest));
  return (s / 60).round().clamp(1, 999);
}

/// El día recortado para [length]. [muscleOf] ayuda a que la versión corta
/// cubra músculos distintos en lugar de repetir el mismo.
WorkoutDay shortenDay(
  WorkoutDay day,
  WorkoutLength length, {
  required int defaultRest,
  MuscleGroup? Function(String exerciseId)? muscleOf,
}) {
  final all = day.activeExercises;
  if (length == WorkoutLength.completa || all.length <= 1) return day;

  final full = dayMinutes(day, defaultRest);
  final express = length == WorkoutLength.expres;
  final budget = (express ? 13 : (full * 0.65).clamp(18, 35)) * 60;
  final maxRest = express ? 45 : 75;

  WorkoutExercise trim(WorkoutExercise e) {
    final rest = e.restSeconds ?? defaultRest;
    final t = e.target;
    // Cardio largo (más de 5 min): la mitad en la rápida, 5 min en la exprés.
    final target = t.isTime && t.min > 300
        ? SetTarget.seconds(express ? 300 : (t.min ~/ 2 ~/ 60) * 60, perSide: t.perSide)
        : t;
    return e.copyWith(
      target: target,
      sets: express ? (e.sets < 2 ? e.sets : 2) : (e.sets > 2 ? e.sets - 1 : e.sets),
      restSeconds: rest > maxRest ? maxRest : rest,
    );
  }

  // Primero un ejercicio por cada músculo (en el orden de la rutina), luego el resto.
  final seen = <MuscleGroup>{};
  final first = <WorkoutExercise>[], later = <WorkoutExercise>[];
  for (final e in all) {
    final m = muscleOf?.call(e.exerciseId);
    (m == null || seen.add(m) ? first : later).add(e);
  }
  final picked = <WorkoutExercise>{};
  var used = 0;
  for (final e in [...first, ...later]) {
    final s = exerciseSeconds(trim(e), defaultRest);
    if (picked.length >= 2 && used + s > budget) continue;
    picked.add(e);
    used += s;
  }
  // Se mantiene el orden original de la rutina.
  final exercises = [for (final e in all) if (picked.contains(e)) trim(e)];
  final suffix = express ? ' · exprés' : ' · rápida';
  return day.copyWith(title: '${day.title}$suffix', exercises: exercises);
}
