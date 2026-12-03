import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Images kept on disk between launches. [prune] drops the least recently
/// used past [maxBytes].
class ImageDiskCache {
  ImageDiskCache(
    Future<Directory?> directory, {
    http.Client? client,
    this.maxBytes = 300 * 1024 * 1024,
  }) : _directory = directory,
       _client = client ?? http.Client();

  /// Under the app's cache directory, which the system may also clear. Without
  /// one, as in tests, images come from the network each time.
  static final shared = ImageDiskCache(
    getApplicationCacheDirectory()
        .then<Directory?>(
          (cache) => Directory('${cache.path}/images').create(recursive: true),
        )
        .catchError((_) => null),
  );

  final Future<Directory?> _directory;
  final http.Client _client;
  final int maxBytes;

  Future<Uint8List> load(
    Uri url, {
    void Function(int loaded, int? total)? onProgress,
  }) async {
    final file = await _fileFor(url);
    if (file != null) {
      try {
        final bytes = await file.readAsBytes();
        file.setLastModified(DateTime.now()).ignore();
        return bytes;
      } on FileSystemException {
        // Not kept yet.
      }
    }
    final bytes = await _download(url, onProgress);
    if (file != null) await _keep(file, bytes);
    return bytes;
  }

  Future<void> prune() async {
    final directory = await _directory;
    if (directory == null) return;
    final files = [
      await for (final entity in directory.list())
        if (entity is File) (entity, await entity.stat()),
    ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var size = 0;
    for (final (file, stat) in files) {
      size += stat.size;
      if (size > maxBytes) await file.delete().then((_) {}, onError: (_) {});
    }
  }

  Future<File?> _fileFor(Uri url) async {
    final directory = await _directory;
    if (directory == null) return null;
    final name = sha256.convert(utf8.encode(url.toString()));
    return File('${directory.path}/$name');
  }

  Future<Uint8List> _download(
    Uri url,
    void Function(int loaded, int? total)? onProgress,
  ) async {
    final response = await _client.send(http.Request('GET', url));
    if (response.statusCode != HttpStatus.ok) {
      response.stream.drain<void>().ignore();
      throw HttpException('status ${response.statusCode}', uri: url);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      onProgress?.call(bytes.length, response.contentLength);
    }
    return bytes.takeBytes();
  }

  /// Two loads of one image may race: each writes its own file first.
  Future<void> _keep(File file, Uint8List bytes) async {
    final partial = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
    } on FileSystemException {
      partial.delete().ignore();
    }
  }
}

/// A network image that [ImageDiskCache] keeps on disk.
@immutable
class DiskImage extends ImageProvider<DiskImage> {
  const DiskImage(this.url, {this.cache});

  final Uri url;

  /// [ImageDiskCache.shared] unless given.
  final ImageDiskCache? cache;

  @override
  Future<DiskImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(DiskImage key, ImageDecoderCallback decode) {
    final chunks = StreamController<ImageChunkEvent>();
    return MultiFrameImageStreamCompleter(
      codec: _load(decode, chunks),
      chunkEvents: chunks.stream,
      scale: 1,
      debugLabel: '$url',
      informationCollector: () => [DiagnosticsProperty('Image URL', url)],
    );
  }

  Future<ui.Codec> _load(
    ImageDecoderCallback decode,
    StreamController<ImageChunkEvent> chunks,
  ) async {
    try {
      final bytes = await (cache ?? ImageDiskCache.shared).load(
        url,
        onProgress: (loaded, total) => chunks.add(
          ImageChunkEvent(
            cumulativeBytesLoaded: loaded,
            expectedTotalBytes: total,
          ),
        ),
      );
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } finally {
      unawaited(chunks.close());
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DiskImage && other.url == url && other.cache == cache;

  @override
  int get hashCode => Object.hash(url, cache);

  @override
  String toString() => 'DiskImage($url)';
}

/// [image] decoded so its shorter side is [side] pixels, enough to cover a
/// square that size, as a profile picture covers its circle.
@immutable
class CoverImage extends ImageProvider<CoverImage> {
  const CoverImage(this.image, {required this.side});

  final DiskImage image;
  final int side;

  @override
  Future<CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(CoverImage key, ImageDecoderCallback decode) =>
      image.loadImage(
        image,
        (buffer, {getTargetSize}) => decode(
          buffer,
          getTargetSize: (width, height) => coverSize(width, height, side),
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is CoverImage && other.image == image && other.side == side;

  @override
  int get hashCode => Object.hash(image, side);

  @override
  String toString() => 'CoverImage($image, side: $side)';
}

/// An image [width] by [height] shrunk until its shorter side is [side],
/// never enlarged.
@visibleForTesting
ui.TargetImageSize coverSize(int width, int height, int side) {
  final scale = side / min(width, height);
  if (scale >= 1) return const ui.TargetImageSize();
  return ui.TargetImageSize(
    width: (width * scale).ceil(),
    height: (height * scale).ceil(),
  );
}
