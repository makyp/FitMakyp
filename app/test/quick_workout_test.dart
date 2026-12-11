import 'package:fitmakyp/core/data/seed_exercises.dart';
import 'package:fitmakyp/core/data/seed_plan.dart';
import 'package:fitmakyp/features/workout/domain/quick_workout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final muscles = {for (final e in seedExercises) e.id: e.primaryMuscle};
  final days = buildSeedPlan().days.where((d) => d.isTraining && d.activeExercises.length >= 3).toList();

  test('la rutina completa no cambia', () {
    final d = days.first;
    expect(identical(shortenDay(d, WorkoutLength.completa, defaultRest: 90), d), isTrue);
  });

  test('rápida y exprés duran menos, conservan el orden y no tocan el plan', () {
    expect(days, isNotEmpty);
    for (final d in days) {
      final full = dayMinutes(d, 90);
      final quick = shortenDay(d, WorkoutLength.rapida, defaultRest: 90, muscleOf: (id) => muscles[id]);
      final exp = shortenDay(d, WorkoutLength.expres, defaultRest: 90, muscleOf: (id) => muscles[id]);
      expect(dayMinutes(quick, 90), lessThan(full), reason: d.title);
      expect(dayMinutes(exp, 90), lessThanOrEqualTo(dayMinutes(quick, 90)), reason: d.title);
      expect(dayMinutes(exp, 90), lessThanOrEqualTo(18), reason: d.title);
      expect(exp.activeExercises.length, greaterThanOrEqualTo(2));
      for (final e in exp.activeExercises) {
        expect(e.sets, lessThanOrEqualTo(2));
        expect(e.restSeconds, lessThanOrEqualTo(45));
      }
      final order = [for (final e in d.activeExercises) e.id];
      final kept = [for (final e in quick.activeExercises) e.id];
      expect(kept, orderedEquals(order.where(kept.contains)));
      expect(quick.id, d.id);
      expect(quick.title, contains('rápida'));
      // El día original sigue igual.
      expect(d.activeExercises.length, greaterThanOrEqualTo(quick.activeExercises.length));
    }
  });
}
