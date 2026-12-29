// Capturas de la galería para revisarlas a ojo. Solo se ejecuta con FM_SHOTS=<carpeta>.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fitmakyp/app_scope.dart';
import 'package:fitmakyp/core/models/body.dart';
import 'package:fitmakyp/core/storage/local_store.dart';
import 'package:fitmakyp/core/theme/app_theme.dart';
import 'package:fitmakyp/features/evolution/state/body_repository.dart';
import 'package:fitmakyp/features/evolution/ui/record_form_screen.dart';
import 'package:fitmakyp/features/history/ui/month_screen.dart';
import 'package:fitmakyp/features/morning/morning_log.dart';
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


WorkoutSession _s(String id, DateTime at) => WorkoutSession(
      id: id, planId: 'p', dayId: 'd', dayTitle: 'Glúteos y piernas', startedAt: at,
      finishedAt: at.add(const Duration(minutes: 42)), status: SessionStatus.completed,
      exercises: [
        SessionExercise(
          workoutExerciseId: 'w', exerciseId: 'hip_thrust', name: 'Hip thrust', plannedSets: 3,
          target: const SetTarget.reps(12), restSeconds: 60,
          sets: [for (var i = 1; i <= 3; i++) ExerciseSetLog(setNumber: i, result: SetResult.completed, repsDone: 12, weightKg: 10, finishedAt: at)],
        ),
      ],
    );

void main() {
  final out = Platform.environment['FM_SHOTS'];
  testWidgets('capturas de calendario y evolución de fotos', (tester) async {
    if (out == null) return;
    const fonts = 'C:/src/flutter/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      await _font('Roboto', ['$fonts/roboto-regular.ttf', '$fonts/roboto-medium.ttf', '$fonts/roboto-bold.ttf']);
      await _font('MaterialIcons', ['$fonts/materialicons-regular.otf']);
    });
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = await LocalStore.open();
    final settings = SettingsRepository(store);
    final library = LibraryRepository(store);
    final plans = PlanRepository(store);
    final history = HistoryRepository(store);
    final workout = WorkoutController(store: store, history: history, library: library, settings: settings);
    final photos = MemoryPhotoStore();
    final body = BodyRepository(store, photos);
    final goals = GoalsRepository(store);
    final pet = PetRepository(store);
    final habits = HabitsRepository(store);
    final rewards = RewardsService(history: history, body: body, goals: goals, pet: pet, plans: plans, habits: habits, store: store);

    final now = DateTime.now();
    final y = now.year, mo = now.month;
    for (final d in [2, 3, 5, 8, 9, 10, 12, 15, 16, 17, 19, 22, 23]) {
      if (d > now.day) continue;
      await history.add(_s('s$d', DateTime(y, mo, d, 18)));
    }
    for (final d in [2, 3, 4, 5, 9, 10, 11, 16, 17, 18, 23, 24]) {
      if (d <= now.day) await habits.addGlass(DateTime(y, mo, d), 8);
    }
    for (final d in [3, 5, 9, 10, 16, 17, 22]) {
      if (d <= now.day) await MorningLog.markDone(store, DateTime(y, mo, d));
    }
    Future<String> p(String f) => tester.runAsync(() => photos.save(File('assets/exercises/figures/$f.png').readAsBytesSync())).then((v) => v!);
    await body.saveRecord(date: DateTime(y, mo - 3, 1), values: const {}, photoIds: {PhotoAngle.posterior: await p('guardia'), PhotoAngle.frontal: await p('jab')});
    await body.saveRecord(date: DateTime(y, mo - 2, 1), values: const {}, photoIds: {PhotoAngle.posterior: await p('esquiva')});
    await body.saveRecord(date: DateTime(y, mo - 1, 1), values: const {}, photoIds: {PhotoAngle.posterior: await p('gancho')});
    final last = await body.saveRecord(date: DateTime(y, mo, 1), values: const {}, photoIds: {PhotoAngle.posterior: await p('directo'), PhotoAngle.frontal: await p('uppercut')});

    final key = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        store: store, body: body, goals: goals, pet: pet, rewards: rewards, habits: habits,
        settings: settings, library: library, plans: plans, history: history, workout: workout,
        child: MaterialApp(navigatorKey: nav, debugShowCheckedModeBanner: false, theme: buildTheme(dark: true), home: const MonthScreen()),
      ),
    ));

    Future<void> shot(String name) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 400));
      }
      for (final e in find.byType(Image).evaluate()) {
        await tester.runAsync(() => precacheImage((e.widget as Image).image, e));
      }
      await tester.pump(const Duration(milliseconds: 400));
      final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await tester.runAsync(() => b.toImage(pixelRatio: 1));
      final png = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    }

    await tester.tap(find.byKey(ValueKey('cal_${now.day >= 9 ? 9 : 1}')));
    await tester.pump();
    await shot('7_calendario');

    nav.currentState!.push(MaterialPageRoute(builder: (_) => RecordFormScreen(recordId: last.id)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Posterior').first);
    await tester.pump(const Duration(milliseconds: 500));
    await shot('8_registro_opciones');
    await tester.tap(find.byKey(const ValueKey('photo_evolution')));
    await tester.pump(const Duration(milliseconds: 500));
    await shot('9_evolucion_espalda');
  });
}
