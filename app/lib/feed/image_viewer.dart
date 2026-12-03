import 'package:material_ui/material_ui.dart';

import 'disk_image.dart';
import 'note_view.dart';

/// Opens [images] full screen, on the one at [index].
Future<void> openImages(
  BuildContext context,
  List<Uri> images, {
  int index = 0,
}) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    opaque: false,
    pageBuilder: (context, _, _) => ImageViewer(images: images, index: index),
    transitionsBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

/// Images full screen: a pinch or a double tap zooms, a swipe sideways goes
/// to the next one, and a swipe up or down closes them unless zoomed.
class ImageViewer extends StatefulWidget {
  const ImageViewer({super.key, required this.images, this.index = 0});

  final List<Uri> images;
  final int index;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late final _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;
  bool _zoomed = false;
  double _drag = 0;
  bool _dragging = false;

  static const _closeDistance = 120.0;
  static const _closeVelocity = 800.0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onDrag(double dy) => setState(() {
    _dragging = true;
    _drag += dy;
  });

  void _onDragEnd(double velocity) {
    if (!_dragging) return;
    if (_drag.abs() > _closeDistance || velocity.abs() > _closeVelocity) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _dragging = false;
      _drag = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final shown = (1 - _drag.abs() / 400).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: shown),
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 200),
            transform: Matrix4.translationValues(0, _drag, 0),
            child: PageView.builder(
              controller: _pages,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
              itemCount: images.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => _ZoomableImage(
                url: images[index],
                onZoomed: (zoomed) => setState(() => _zoomed = zoomed),
                onDrag: _onDrag,
                onDragEnd: _onDragEnd,
              ),
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: BackButton(color: Colors.white),
              ),
            ),
          ),
          if (images.length > 1)
            SafeArea(
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${_index + 1}/${images.length}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    required this.url,
    required this.onZoomed,
    required this.onDrag,
    required this.onDragEnd,
  });

  final Uri url;
  final ValueChanged<bool> onZoomed;

  /// A one finger drag while not zoomed, by its vertical move.
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..addListener(() => _transform.value = _zoomTween.evaluate(_zoom));
  Matrix4Tween _zoomTween = Matrix4Tween();
  Offset _doubleTapAt = Offset.zero;
  bool _zoomed = false;

  static const _doubleTapScale = 2.5;

  // Sharp enough to zoom into, without decoding a huge photo in full.
  static const _sharpness = 2;

  @override
  void dispose() {
    _zoom.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _checkZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomed(zoomed);
  }

  // Zooms in around the tap, keeping that point where it is.
  void _toggleZoom() {
    const scale = _doubleTapScale;
    final target = _zoomed
        ? Matrix4.identity()
        : (Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(
            -_doubleTapAt.dx * (scale - 1),
            -_doubleTapAt.dy * (scale - 1),
            0,
          ));
    _zoomTween = Matrix4Tween(begin: _transform.value, end: target);
    _zoom.forward(from: 0).whenComplete(_checkZoom);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final sharp = ResizeImage(
      DiskImage(widget.url),
      width: (media.size.width * media.devicePixelRatio * _sharpness).round(),
      policy: ResizeImagePolicy.fit,
    );
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        maxScale: 5,
        panEnabled: _zoomed,
        onInteractionUpdate: (details) {
          if (!_zoomed && details.pointerCount == 1) {
            widget.onDrag(details.focalPointDelta.dy);
          }
        },
        onInteractionEnd: (details) {
          _checkZoom();
          if (!_zoomed) widget.onDragEnd(details.velocity.pixelsPerSecond.dy);
        },
        child: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The feed already decoded this one: it shows while the sharp
              // one loads.
              Image(
                image: feedImage(context, widget.url),
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(child: CircularProgressIndicator()),
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 48,
                  ),
                ),
              ),
              Image(
                image: sharp,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
