// Capturas de la galería para revisarlas a ojo. Solo se ejecuta con FM_SHOTS=<carpeta>.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fitmakyp/app_scope.dart';
import 'package:fitmakyp/core/storage/local_store.dart';
import 'package:fitmakyp/core/theme/app_theme.dart';
import 'package:fitmakyp/features/evolution/state/body_repository.dart';
import 'package:fitmakyp/features/evolution/ui/silhouette_screen.dart';
import 'package:fitmakyp/core/data/seed_exercises.dart';
import 'package:fitmakyp/core/models/exercise.dart';
import 'package:fitmakyp/core/models/session.dart';
import 'package:fitmakyp/features/goals/state/goals_repository.dart';
import 'package:fitmakyp/features/goals/state/rewards_service.dart';
import 'package:fitmakyp/features/habits/state/habits_repository.dart';
import 'package:fitmakyp/features/history/state/history_repository.dart';
import 'package:fitmakyp/features/library/state/library_repository.dart';
import 'package:fitmakyp/features/pet/state/pet_repository.dart';
import 'package:fitmakyp/features/plans/state/plan_repository.dart';
import 'package:fitmakyp/features/settings/state/settings_repository.dart';
import 'package:fitmakyp/features/workout/state/workout_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}


WorkoutSession _s(String id, DateTime at, List<(String, int, int, double?)> exs) => WorkoutSession(
      id: id, planId: 'p', dayId: 'd', dayTitle: 'Día', startedAt: at,
      finishedAt: at.add(const Duration(minutes: 45)), status: SessionStatus.completed,
      exercises: [
        for (final (ex, sets, reps, kg) in exs)
          SessionExercise(
            workoutExerciseId: ex, exerciseId: ex, name: seedExercises.firstWhere((e) => e.id == ex).name,
            plannedSets: sets, target: SetTarget.reps(reps), restSeconds: 60,
            sets: [for (var i = 1; i <= sets; i++) ExerciseSetLog(setNumber: i, result: SetResult.completed, repsDone: reps, weightKg: kg, finishedAt: at)],
          ),
      ],
    );

void main() {
  final out = Platform.environment['FM_SHOTS'];
  testWidgets('captura del progreso muscular', (tester) async {
    if (out == null) return;
    const fonts = 'C:/src/flutter/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      await _font('Roboto', ['$fonts/roboto-regular.ttf', '$fonts/roboto-medium.ttf', '$fonts/roboto-bold.ttf']);
      await _font('MaterialIcons', ['$fonts/materialicons-regular.otf']);
    });
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = await LocalStore.open();
    final settings = SettingsRepository(store);
    final library = LibraryRepository(store);
    final plans = PlanRepository(store);
    final history = HistoryRepository(store);
    final workout = WorkoutController(store: store, history: history, library: library, settings: settings);
    final body = BodyRepository(store, MemoryPhotoStore());
    final goals = GoalsRepository(store);
    final pet = PetRepository(store);
    final habits = HabitsRepository(store);
    final rewards = RewardsService(history: history, body: body, goals: goals, pet: pet, plans: plans, habits: habits, store: store);
    final now = DateTime.now();
    DateTime ago(int d) => now.subtract(Duration(days: d));
    // Mes anterior: piernas con poco peso, pecho fuerte. Este mes: más peso en piernas, menos pecho, espalda nueva.
    for (final d in [55, 48, 41, 34]) {
      await history.add(_s('a$d', ago(d), [('sentadilla_mancuernas', 3, 12, 6), ('hip_thrust', 3, 12, 10), ('press_pecho_en_banco', 4, 10, 8)]));
    }
    for (final d in [26, 19, 12, 5]) {
      await history.add(_s('b$d', ago(d), [('sentadilla_mancuernas', 3, 12, 10), ('hip_thrust', 4, 12, 14), ('press_pecho_en_banco', 2, 10, 8), ('remo_con_mancuerna', 3, 12, 8)]));
    }
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        store: store, body: body, goals: goals, pet: pet, rewards: rewards, habits: habits,
        settings: settings, library: library, plans: plans, history: history, workout: workout,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark: true), home: const SilhouetteScreen()),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await tester.runAsync(() => b.toImage(pixelRatio: 1));
    final png = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
    File('$out/6_progreso.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
