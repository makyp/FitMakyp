import 'package:flutter/material.dart';

import '../../../app_scope.dart';
import '../../../core/models/exercise.dart';
import '../../../core/models/plan.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/quick_workout.dart';
import 'session_screen.dart';

/// Inicia (o retoma) un entrenamiento y abre la pantalla de sesión.
Future<void> startWorkout(BuildContext context, WorkoutDay day) async {
  final scope = AppScope.of(context);
  final controller = scope.workout;
  final active = controller.session;

  if (active != null && active.dayId == day.id) {
    await openSession(context);
    return;
  }
  if (active != null) {
    final replace = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tienes un entrenamiento a medias'),
        content: Text('"${active.dayTitle}" sigue en curso. ¿Quieres descartarlo y empezar este?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Empezar nuevo')),
        ],
      ),
    );
    if (replace != true) return;
  }
  if (day.activeExercises.isEmpty) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Este día no tiene ejercicios activos. Añádelos en Editar rutina.')),
    );
    return;
  }
  // Si el día tiene varios ejercicios, se puede elegir una versión más corta.
  var chosen = day;
  if (day.activeExercises.length >= 3) {
    if (!context.mounted) return;
    final picked = await pickWorkoutLength(context, day);
    if (picked == null) return;
    chosen = picked;
  }
  await controller.start(scope.plans.active, chosen);
  if (context.mounted) await openSession(context);
}

Future<void> openSession(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const SessionScreen()));

/// Hoja "¿Cuánto tiempo tienes?". Devuelve el día (completo o recortado) o null si se cancela.
Future<WorkoutDay?> pickWorkoutLength(BuildContext context, WorkoutDay day) {
  final scope = AppScope.of(context);
  final rest = scope.settings.settings.defaultRestSeconds;
  MuscleGroup? muscle(String id) => scope.library.byId(id)?.primaryMuscle;
  final options = [
    for (final l in WorkoutLength.values) (l, shortenDay(day, l, defaultRest: rest, muscleOf: muscle)),
  ];
  return showModalBottomSheet<WorkoutDay>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('¿Cuánto tiempo tienes hoy?', style: t.titleLarge),
              const SizedBox(height: 4),
              Text('Tu rutina guardada no cambia: solo eliges la versión de hoy.',
                  style: t.bodySmall?.copyWith(color: FmColors.muted)),
              const SizedBox(height: 12),
              for (final (l, d) in options)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    key: ValueKey('length_${l.name}'),
                    leading: Text(l.emoji, style: const TextStyle(fontSize: 26)),
                    title: Text('${l.label} · ~${dayMinutes(d, rest)} min'),
                    subtitle: Text('${d.activeExercises.length} ejercicios · ${l.detail}'),
                    trailing: const Icon(Icons.play_arrow_rounded),
                    onTap: () => Navigator.pop(ctx, d),
                  ),
                ),
              Text('Sin contar calentamiento ni estiramientos.',
                  textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: FmColors.muted)),
            ],
          ),
        ),
      );
    },
  );
}
