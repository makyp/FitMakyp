import 'package:flutter/material.dart';

import '../../../app_scope.dart';
import '../../../core/models/body.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/progress_photo.dart';

/// Una foto de progreso con su registro.
class GalleryPhoto {
  const GalleryPhoto({required this.recordId, required this.date, required this.angle, required this.photoId});
  final String recordId;
  final DateTime date;
  final PhotoAngle angle;
  final String photoId;

  String get label => '${formatShortDate(date)} ${date.year} · ${angle.label}';
}

/// Todas las fotos de los registros, de la más reciente a la más antigua.
List<GalleryPhoto> galleryPhotos(List<ProgressRecord> records, {PhotoAngle? angle}) => [
      for (final r in records.reversed)
        for (final a in PhotoAngle.values)
          if (r.photos[a] != null && (angle == null || angle == a))
            GalleryPhoto(recordId: r.id, date: r.date, angle: a, photoId: r.photos[a]!),
    ];

/// Orden antes / después de dos fotos (la más antigua primero).
(GalleryPhoto, GalleryPhoto) beforeAfter(GalleryPhoto a, GalleryPhoto b) => a.date.isAfter(b.date) ? (b, a) : (a, b);

/// Galería: todas tus fotos, ampliables, y comparación antes / después.
class PhotoGalleryScreen extends StatefulWidget {
  const PhotoGalleryScreen({super.key});

  @override
  State<PhotoGalleryScreen> createState() => _PhotoGalleryScreenState();
}

class _PhotoGalleryScreenState extends State<PhotoGalleryScreen> {
  PhotoAngle? _angle;
  bool _selecting = false;
  final _selected = <String>[]; // ids de foto, en el orden en que se eligieron

  void _toggle(GalleryPhoto p) {
    setState(() {
      if (_selected.remove(p.photoId)) return;
      if (_selected.length == 2) _selected.removeAt(0);
      _selected.add(p.photoId);
    });
  }

  void _compare(List<GalleryPhoto> all) {
    final picked = [for (final id in _selected) all.firstWhere((p) => p.photoId == id)];
    final (before, after) = beforeAfter(picked[0], picked[1]);
    Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoCompareScreen(before: before, after: after)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final records = AppScope.of(context).body.records;
    final everything = galleryPhotos(records);
    final photos = galleryPhotos(records, angle: _angle);
    final angles = PhotoAngle.values.where((a) => everything.any((p) => p.angle == a)).toList();

    // Agrupadas por registro (fecha).
    final groups = <String, List<GalleryPhoto>>{};
    for (final p in photos) {
      groups.putIfAbsent(p.recordId, () => []).add(p);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_selecting ? 'Elige 2 fotos' : 'Mis fotos'),
        actions: [
          if (everything.length >= 2)
            TextButton.icon(
              key: const ValueKey('gallery_compare_mode'),
              onPressed: () => setState(() {
                _selecting = !_selecting;
                _selected.clear();
              }),
              icon: Icon(_selecting ? Icons.close_rounded : Icons.compare_rounded),
              label: Text(_selecting ? 'Cancelar' : 'Comparar'),
            ),
        ],
      ),
      bottomNavigationBar: _selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  key: const ValueKey('gallery_compare_go'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _selected.length == 2 ? () => _compare(everything) : null,
                  icon: const Icon(Icons.compare_rounded),
                  label: Text('COMPARAR ANTES Y DESPUÉS (${_selected.length}/2)'),
                ),
              ),
            )
          : null,
      body: everything.isEmpty
          ? const Center(
              child: EmptyHint(
                icon: Icons.photo_library_outlined,
                title: 'Aún no tienes fotos',
                text: 'Añade fotos al hacer un registro de tu evolución. Se quedan solo en tu teléfono.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (_selecting)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Toca dos fotos (por ejemplo, la primera y la última del mismo ángulo).',
                        style: t.bodySmall?.copyWith(color: FmColors.muted)),
                  ),
                if (angles.length > 1)
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Todas (${everything.length})'),
                        selected: _angle == null,
                        onSelected: (_) => setState(() => _angle = null),
                      ),
                      for (final a in angles)
                        ChoiceChip(
                          label: Text(a.label),
                          selected: _angle == a,
                          onSelected: (_) => setState(() => _angle = a),
                        ),
                    ],
                  ),
                for (final g in groups.values) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
                    child: Text(formatLongDate(g.first.date), style: t.titleSmall),
                  ),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 3 / 4,
                    children: [
                      for (final p in g)
                        _Tile(
                          key: ValueKey('photo_${p.photoId}'),
                          photo: p,
                          order: _selecting ? _selected.indexOf(p.photoId) : -1,
                          onTap: () => _selecting
                              ? _toggle(p)
                              : Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PhotoViewerScreen(photos: photos, initial: photos.indexOf(p)),
                                  ),
                                ),
                          onLongPress: () => setState(() {
                            _selecting = true;
                            if (!_selected.contains(p.photoId)) _toggle(p);
                          }),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.photo, required this.order, required this.onTap, required this.onLongPress});
  final GalleryPhoto photo;
  final int order; // -1 = no elegida; 0 = primera; 1 = segunda
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Hero(tag: 'photo_${photo.photoId}', child: ProgressPhoto(photoId: photo.photoId)),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0x99000000)],
                    ),
                  ),
                  child: Text(photo.angle.label,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ),
              if (order >= 0) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: FmColors.primary, width: 4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: FmColors.primary,
                    child: Text('${order + 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Foto a pantalla completa: pellizca o toca dos veces para ampliar; desliza para pasar.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({super.key, required this.photos, required this.initial});
  final List<GalleryPhoto> photos;
  final int initial;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// La primera foto del mismo ángulo (el "antes" natural).
  GalleryPhoto? _firstOfAngle(GalleryPhoto p) {
    final same = widget.photos.where((x) => x.angle == p.angle && x.photoId != p.photoId).toList();
    if (same.isEmpty) return null;
    same.sort((a, b) => a.date.compareTo(b.date));
    return same.first;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos[_index];
    final first = _firstOfAngle(p);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(p.label, style: const TextStyle(fontSize: 16)),
        actions: [
          if (first != null)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () {
                final (before, after) = beforeAfter(first, p);
                Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoCompareScreen(before: before, after: after)));
              },
              icon: const Icon(Icons.compare_rounded),
              label: Text(first.date.isBefore(p.date) ? 'Vs. la primera' : 'Vs. la última'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pages,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              itemCount: widget.photos.length,
              onPageChanged: (i) => setState(() {
                _index = i;
                _zoomed = false;
              }),
              itemBuilder: (_, i) => ZoomablePhoto(
                key: ValueKey(widget.photos[i].photoId),
                photoId: widget.photos[i].photoId,
                hero: true,
                onZoomChanged: (z) => setState(() => _zoomed = z),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${_index + 1} de ${widget.photos.length} · pellizca o toca dos veces para ampliar',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Foto ampliable. Si se pasa [controller], el zoom se comparte (para comparar la misma zona).
class ZoomablePhoto extends StatefulWidget {
  const ZoomablePhoto({super.key, required this.photoId, this.controller, this.onZoomChanged, this.hero = false});
  final String photoId;
  final TransformationController? controller;
  final ValueChanged<bool>? onZoomChanged;
  final bool hero;

  @override
  State<ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<ZoomablePhoto> {
  late final TransformationController _own = TransformationController();
  TransformationController get _c => widget.controller ?? _own;
  TapDownDetails? _tap;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _doubleTap() {
    final zoomed = _c.value.getMaxScaleOnAxis() > 1.05;
    if (zoomed) {
      _c.value = Matrix4.identity();
    } else {
      final pos = _tap?.localPosition ?? Offset.zero;
      const s = 2.5;
      _c.value = Matrix4.identity()
        ..translateByDouble(-pos.dx * (s - 1), -pos.dy * (s - 1), 0, 1)
        ..scaleByDouble(s, s, 1, 1);
    }
    widget.onZoomChanged?.call(!zoomed);
  }

  @override
  Widget build(BuildContext context) {
    Widget img = ProgressPhoto(photoId: widget.photoId, fit: BoxFit.contain);
    if (widget.hero) img = Hero(tag: 'photo_${widget.photoId}', child: img);
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _c,
        minScale: 1,
        maxScale: 6,
        onInteractionEnd: (_) => widget.onZoomChanged?.call(_c.value.getMaxScaleOnAxis() > 1.05),
        child: SizedBox.expand(child: img),
      ),
    );
  }
}

/// Antes y después: lado a lado con zoom sincronizado, o superpuestas con deslizador.
class PhotoCompareScreen extends StatefulWidget {
  const PhotoCompareScreen({super.key, required this.before, required this.after});
  final GalleryPhoto before;
  final GalleryPhoto after;

  @override
  State<PhotoCompareScreen> createState() => _PhotoCompareScreenState();
}

class _PhotoCompareScreenState extends State<PhotoCompareScreen> {
  final _zoom = TransformationController();
  bool _slider = false;
  double _split = 0.5;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.before, a = widget.after;
    final days = dateOnly(a.date).difference(dateOnly(b.date)).inDays;
    Widget tag(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
          child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(days == 0 ? 'Antes y después' : 'Antes y después · $days días', style: const TextStyle(fontSize: 17)),
        actions: [
          IconButton(
            tooltip: _slider ? 'Lado a lado' : 'Deslizador',
            onPressed: () => setState(() => _slider = !_slider),
            icon: Icon(_slider ? Icons.view_column_rounded : Icons.compare_rounded),
          ),
          IconButton(
            tooltip: 'Quitar zoom',
            onPressed: () => _zoom.value = Matrix4.identity(),
            icon: const Icon(Icons.zoom_out_map_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _slider
                ? InteractiveViewer(
                    transformationController: _zoom,
                    minScale: 1,
                    maxScale: 6,
                    child: LayoutBuilder(
                      builder: (_, c) => Stack(
                        fit: StackFit.expand,
                        children: [
                          ProgressPhoto(photoId: a.photoId, fit: BoxFit.contain),
                          ClipRect(
                            clipper: _LeftClip(_split),
                            child: ColoredBox(
                              color: Colors.black,
                              child: ProgressPhoto(photoId: b.photoId, fit: BoxFit.contain),
                            ),
                          ),
                          Positioned(
                            left: c.maxWidth * _split - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  )
                : Row(
                    children: [
                      for (final (p, label) in [(b, 'Antes'), (a, 'Después')])
                        Expanded(
                          child: ClipRect(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ZoomablePhoto(photoId: p.photoId, controller: _zoom),
                                Positioned(left: 8, top: 8, child: IgnorePointer(child: tag(label))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_slider)
                    Row(
                      children: [
                        tag('Antes'),
                        Expanded(
                          child: Slider(
                            value: _split,
                            onChanged: (v) => setState(() => _split = v),
                            activeColor: Colors.white,
                            inactiveColor: Colors.white24,
                          ),
                        ),
                        tag('Después'),
                      ],
                    ),
                  Row(
                    children: [
                      Expanded(child: Text('Antes: ${b.label}', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                      Expanded(
                        child: Text('Después: ${a.label}',
                            textAlign: TextAlign.end, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _slider
                        ? 'Mueve la barra para pasar de una a otra. Pellizca para ampliar.'
                        : 'Pellizca una foto: las dos se amplían igual para comparar la misma zona.',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LeftClip extends CustomClipper<Rect> {
  _LeftClip(this.split);
  final double split;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * split, size.height);
  @override
  bool shouldReclip(_LeftClip old) => old.split != split;
}
