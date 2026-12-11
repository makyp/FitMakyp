// Capturas de la galería para revisarlas a ojo. Solo se ejecuta con FM_SHOTS=<carpeta>.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fitmakyp/app_scope.dart';
import 'package:fitmakyp/core/models/body.dart';
import 'package:fitmakyp/core/storage/local_store.dart';
import 'package:fitmakyp/core/theme/app_theme.dart';
import 'package:fitmakyp/features/evolution/state/body_repository.dart';
import 'package:fitmakyp/features/evolution/ui/photo_gallery_screen.dart';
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

void main() {
  final out = Platform.environment['FM_SHOTS'];
  testWidgets('capturas de la galería', (tester) async {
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

    // Fotos de muestra (ilustraciones de la app en lugar de fotos reales).
    Future<String> p(String f) => tester.runAsync(() => photos.save(File('assets/exercises/figures/$f.png').readAsBytesSync())).then((v) => v!);
    await body.saveRecord(date: DateTime(2026, 9, 1), values: const {}, photoIds: {PhotoAngle.frontal: await p('guardia'), PhotoAngle.lateral: await p('esquiva')});
    await body.saveRecord(date: DateTime(2026, 10, 15), values: const {}, photoIds: {PhotoAngle.frontal: await p('jab'), PhotoAngle.lateral: await p('gancho')});
    await body.saveRecord(date: DateTime(2026, 12, 1), values: const {}, photoIds: {PhotoAngle.frontal: await p('directo'), PhotoAngle.lateral: await p('uppercut'), PhotoAngle.posterior: await p('guardia_paso')});

    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        store: store, body: body, goals: goals, pet: pet, rewards: rewards, habits: habits,
        settings: settings, library: library, plans: plans, history: history, workout: workout,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark: true), home: const PhotoGalleryScreen()),
      ),
    ));

    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 400));
      }
      // Decodifica las imágenes que estén en pantalla.
      for (final e in find.byType(Image).evaluate()) {
        final w = e.widget as Image;
        await tester.runAsync(() => precacheImage(w.image, e));
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> shot(String name) async {
      await settle();
      final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await tester.runAsync(() => b.toImage(pixelRatio: 1));
      final png = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    }

    await shot('1_galeria');
    await tester.tap(find.byKey(ValueKey('photo_${body.records.last.photos[PhotoAngle.frontal]}')));
    await tester.pump();
    await shot('2_ampliada');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gallery_compare_mode')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('photo_${body.records.first.photos[PhotoAngle.frontal]}')));
    await tester.tap(find.byKey(ValueKey('photo_${body.records.last.photos[PhotoAngle.frontal]}')));
    await tester.pump();
    await shot('3_elegir');
    await tester.tap(find.byKey(const ValueKey('gallery_compare_go')));
    await tester.pump();
    await shot('4_antes_despues');
    await tester.tap(find.byTooltip('Deslizador'));
    await tester.pump();
    await shot('5_deslizador');
  });
}
