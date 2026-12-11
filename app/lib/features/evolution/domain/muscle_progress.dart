/// Progreso unificado por músculo: un solo número que junta cuánto entrenas (series y repeticiones)
/// y con qué intensidad (peso o dificultad), comparado con el periodo anterior.
/// Lógica pura para poder probarla.
library;

import 'dart:ui' show Color;

import '../../../core/models/exercise.dart';
import '../../../core/models/session.dart';
import '../../../core/utils/format.dart';
import 'muscle_map.dart';

/// Intensidad de una serie: con peso, 1 + kg/10 (10 kg = el doble que sin peso);
/// sin peso, según la dificultad del ejercicio.
double setIntensity(double? weightKg, Difficulty difficulty) {
  if (weightKg != null && weightKg > 0) return 1 + weightKg / 10;
  return switch (difficulty) {
    Difficulty.principiante => 1.0,
    Difficulty.intermedio => 1.3,
    Difficulty.avanzado => 1.6,
  };
}

/// Repeticiones equivalentes de una serie (en ejercicios por tiempo, 3 segundos = 1 repetición).
double setReps(ExerciseSetLog s, SetTarget target) {
  final per = target.perSide ? 2 : 1;
  if (target.isTime) return target.min / 3 * per;
  return (s.repsDone ?? target.min).toDouble() * per;
}

/// Puntos de esfuerzo de una serie = repeticiones × intensidad.
double setEffort(ExerciseSetLog s, SetTarget target, Difficulty difficulty) =>
    setReps(s, target) * setIntensity(s.weightKg, difficulty);

/// Cómo va un músculo comparado con el periodo anterior.
enum ProgressTier {
  granSubida('Gran subida', '+25 % o más', Color(0xFF7041B8)),
  subiendo('Subiendo', 'Entre +10 % y +25 %', Color(0xFF4F8FD9)),
  estable('Estable', 'Entre −10 % y +10 %', Color(0xFFF2C14E)),
  bajando('Bajando', '−10 % o menos', Color(0xFFE57373)),
  nuevo('Nuevo', 'No lo entrenabas en el periodo anterior', Color(0xFFDCCBFA)),
  pausa('En pausa', 'Lo entrenabas antes, ahora no', Color(0xFF9E9AA8));

  const ProgressTier(this.label, this.description, this.color);
  final String label;
  final String description;
  final Color color;

  static ProgressTier of(double before, double now) {
    if (before <= 0) return nuevo;
    if (now <= 0) return pausa;
    final pct = (now - before) / before * 100;
    if (pct >= 25) return granSubida;
    if (pct >= 10) return subiendo;
    if (pct > -10) return estable;
    return bajando;
  }
}

/// Esfuerzo de un músculo en el periodo actual y el anterior (puntos por semana).
class MuscleProgress {
  MuscleProgress(this.muscle);
  final MuscleGroup muscle;
  double now = 0;
  double before = 0;

  /// Intensidad media (por repetición) en cada periodo.
  double nowReps = 0, beforeReps = 0;

  bool get trained => now > 0 || before > 0;
  ProgressTier get tier => ProgressTier.of(before, now);

  /// Cambio en %, o null si no hay con qué comparar.
  double? get percent => before <= 0 ? null : (now - before) / before * 100;
  double get intensityNow => nowReps == 0 ? 0 : now / nowReps;
  double get intensityBefore => beforeReps == 0 ? 0 : before / beforeReps;
}

/// Progreso de todos los músculos.
class ProgressMap {
  ProgressMap(this.muscles, {required this.label, required this.beforeLabel});
  final Map<MuscleGroup, MuscleProgress> muscles;

  /// Texto de los periodos: "Últimos 30 días" vs "los 30 días anteriores".
  final String label;
  final String beforeLabel;

  MuscleProgress? of(MuscleGroup m) => muscles[m];

  /// Progreso de una zona: suma de los músculos que la trabajan.
  MuscleProgress zone(BodyZone z) {
    final p = MuscleProgress(z.muscles.first);
    for (final m in z.muscles) {
      final x = muscles[m];
      if (x == null) continue;
      p.now += x.now;
      p.before += x.before;
      p.nowReps += x.nowReps;
      p.beforeReps += x.beforeReps;
    }
    return p;
  }

  /// Músculos con datos, de más subida a más bajada.
  List<MuscleProgress> get ranking {
    final list = muscles.values.where((m) => m.trained && m.muscle != MuscleGroup.cardio).toList();
    double key(MuscleProgress m) => m.percent ?? (m.before <= 0 ? 1000 : -1000);
    return list..sort((a, b) => key(b).compareTo(key(a)));
  }
}

/// Compara el esfuerzo por semana de cada músculo entre dos periodos.
/// - semana / mes: los últimos 7 o 30 días contra los 7 o 30 anteriores.
/// - todo: tus primeras 4 semanas contra las últimas 4 (o la primera mitad contra la segunda si llevas poco).
ProgressMap progressMap(
  List<WorkoutSession> sessions,
  Exercise? Function(String id) exerciseById,
  TrainingPeriod period,
  DateTime now,
) {
  final today = dateOnly(now);
  late DateTime nowFrom, beforeFrom, beforeTo;
  late String label, beforeLabel;
  final done = sessions.where((s) => s.completedSets > 0).toList();
  if (period.days != null) {
    final d = period.days!;
    nowFrom = today.subtract(Duration(days: d - 1));
    beforeTo = nowFrom;
    beforeFrom = nowFrom.subtract(Duration(days: d));
    label = 'Últimos ${period.label}';
    beforeLabel = 'los ${period.label} anteriores';
  } else {
    final first = done.isEmpty ? today : dateOnly(done.map((s) => s.startedAt).reduce((a, b) => a.isBefore(b) ? a : b));
    final total = today.difference(first).inDays + 1;
    final window = total >= 56 ? 28 : (total / 2).ceil();
    beforeFrom = first;
    beforeTo = first.add(Duration(days: window));
    nowFrom = today.subtract(Duration(days: window - 1));
    if (nowFrom.isBefore(beforeTo)) nowFrom = beforeTo;
    label = 'Tus últimas ${window >= 28 ? '4 semanas' : '$window días'}';
    beforeLabel = 'tus primeras ${window >= 28 ? '4 semanas' : '$window días'}';
  }

  final map = <MuscleGroup, MuscleProgress>{};
  for (final s in done) {
    final day = s.startedAt;
    final isNow = !day.isBefore(nowFrom);
    final isBefore = !day.isBefore(beforeFrom) && day.isBefore(beforeTo);
    if (!isNow && !isBefore) continue;
    for (final e in s.exercises) {
      final ex = exerciseById(e.exerciseId);
      if (ex == null) continue;
      for (final set in e.sets.where((x) => x.result == SetResult.completed)) {
        final effort = setEffort(set, e.target, ex.difficulty);
        final reps = setReps(set, e.target);
        void add(MuscleGroup m, double share) {
          final p = map.putIfAbsent(m, () => MuscleProgress(m));
          if (isNow) {
            p.now += effort * share;
            p.nowReps += reps * share;
          } else {
            p.before += effort * share;
            p.beforeReps += reps * share;
          }
        }

        add(ex.primaryMuscle, 1);
        for (final m in ex.secondaryMuscles) {
          if (m != ex.primaryMuscle) add(m, 0.5);
        }
      }
    }
  }
  // Todo en puntos por semana, para que periodos de distinto largo se puedan comparar.
  final nowWeeks = (today.difference(nowFrom).inDays + 1) / 7;
  final beforeWeeks = beforeTo.difference(beforeFrom).inDays.clamp(1, 100000) / 7;
  for (final p in map.values) {
    p.now /= nowWeeks;
    p.nowReps /= nowWeeks;
    p.before /= beforeWeeks;
    p.beforeReps /= beforeWeeks;
  }
  return ProgressMap(map, label: label, beforeLabel: beforeLabel);
}
