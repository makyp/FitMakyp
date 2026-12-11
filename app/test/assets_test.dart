import 'dart:io';

import 'package:fitmakyp/core/data/seed_exercises.dart';
import 'package:fitmakyp/core/models/exercise.dart';
import 'package:fitmakyp/core/utils/gender.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cada ejercicio de la biblioteca tiene sus imágenes y un id único', () {
    final ids = <String>{};
    for (final e in seedExercises) {
      expect(ids.add(e.id), isTrue, reason: 'id repetido: ${e.id}');
      expect(e.media.kind, MediaKind.imagePair, reason: e.id);
      for (final src in [e.media.src, e.media.endSrc]) {
        expect(src, isNotNull, reason: e.id);
        expect(File(src!).existsSync(), isTrue, reason: 'falta $src');
        // Las ilustraciones 3D tienen también la versión para hombre.
        expect(File(genderAsset(src, 'hombre')).existsSync(), isTrue, reason: 'falta versión _m de $src');
      }
      expect(e.instructions, isNotEmpty, reason: e.id);
    }
    expect(seedExercises.length, greaterThanOrEqualTo(67));
    expect(seedExercises.where((e) => e.id.startsWith('boxeo_')), hasLength(8));
  });
}
