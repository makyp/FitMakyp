import 'package:fitmakyp/core/models/body.dart';
import 'package:fitmakyp/features/evolution/ui/photo_gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final records = [
    ProgressRecord(id: 'r1', date: DateTime(2026, 9, 1), photos: const {PhotoAngle.frontal: 'p1', PhotoAngle.lateral: 'p2'}),
    ProgressRecord(id: 'r2', date: DateTime(2026, 10, 1)),
    ProgressRecord(id: 'r3', date: DateTime(2026, 12, 1), photos: const {PhotoAngle.frontal: 'p3'}),
  ];

  test('la galería junta las fotos de todos los registros, la más reciente primero', () {
    final all = galleryPhotos(records);
    expect(all.map((p) => p.photoId), ['p3', 'p1', 'p2']);
    expect(galleryPhotos(records, angle: PhotoAngle.frontal).map((p) => p.photoId), ['p3', 'p1']);
    expect(galleryPhotos(records, angle: PhotoAngle.posterior), isEmpty);
  });

  test('antes y después se ordenan por fecha sin importar el orden elegido', () {
    final all = galleryPhotos(records);
    final (before, after) = beforeAfter(all[0], all[1]);
    expect(before.photoId, 'p1');
    expect(after.photoId, 'p3');
  });
}
