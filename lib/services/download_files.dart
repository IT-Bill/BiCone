import 'dart:convert';
import 'dart:io';

import '../models/video_item.dart';

/// Paths owned by exactly one BVID, independent of the title or its changes.
/// Keep the new layout separate from legacy title-named files. Hex encoding
/// also distinguishes IDs that differ only by case on case-insensitive disks.
class DownloadFiles {
  final String directory;
  final String tempDirectory;
  final String basename;

  factory DownloadFiles({
    required String downloadRoot,
    required String tempRoot,
    required String bvid,
  }) {
    if (bvid.isEmpty) throw ArgumentError.value(bvid, 'bvid', 'Empty video ID');
    final key = utf8
        .encode(bvid)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final name = RegExp(r'^[A-Za-z0-9]+$').hasMatch(bvid) ? bvid : key;
    return DownloadFiles._(
      '$downloadRoot/by-bvid/$key',
      '$tempRoot/by-bvid/$key',
      name,
    );
  }

  DownloadFiles._(this.directory, this.tempDirectory, this.basename);

  String get videoPath => '$tempDirectory/$basename.video.m4s';
  String get audioPath => '$tempDirectory/$basename.audio.m4s';
  String get outputPath => '$directory/$basename.mp4';
  String coverPath(String extension) => '$directory/$basename$extension';

  Future<void> prepare() async {
    for (final path in {directory, tempDirectory}) {
      await Directory(path).create(recursive: true);
    }
  }

  /// Never inspect or delete title-based legacy partial files: ownership of
  /// those files cannot be determined. Remove only this ID's known artifacts.
  Future<void> clean() async {
    for (final path in {directory, tempDirectory}) {
      final dir = Directory(path);
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final isSegment = ['video', 'audio'].any(
          (stream) =>
              name.startsWith('$basename.$stream.m4s.seg') &&
              RegExp(r'^\d+$')
                  .hasMatch(name.substring('$basename.$stream.m4s.seg'.length)),
        );
        if (isSegment ||
            [
              '$basename.video.m4s',
              '$basename.audio.m4s',
              '$basename.mp4',
              '$basename.flv',
              '$basename.jpg',
              '$basename.png',
            ].contains(name)) {
          await entity.delete();
        }
      }
      if (await dir.list().isEmpty) await dir.delete();
      final parent = dir.parent;
      if (await parent.exists() && await parent.list().isEmpty) {
        await parent.delete();
      }
    }
  }

  static String _pathKey(String path) =>
      File(path).absolute.path.replaceAll('\\', '/').toLowerCase();

  static String _stem(String path) =>
      path.replaceFirst(RegExp(r'\.[^./\\]+$'), '');

  /// Existing completed records retain their original paths. An older version
  /// may have assigned the same physical file to two records. When deleting one,
  /// preserve the file and cover as long as another record still refers to it.
  static Future<void> deleteSavedVideo(
    VideoItem video,
    Iterable<VideoItem> records,
  ) async {
    final path = video.localPath;
    if (path == null || path.isEmpty) return;
    final stem = _stem(path);
    final shared = records.any(
      (other) =>
          other.bvid != video.bvid &&
          other.downloadStatus != DownloadStatus.deleted &&
          other.localPath != null &&
          other.localPath!.isNotEmpty &&
          _pathKey(_stem(other.localPath!)) == _pathKey(stem),
    );
    if (shared) return;

    for (final filePath in [path, '$stem.jpg', '$stem.png']) {
      final file = File(filePath);
      if (await file.exists()) await file.delete();
    }
  }
}
