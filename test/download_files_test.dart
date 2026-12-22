import 'dart:io';

import 'package:bicone/models/video_item.dart';
import 'package:bicone/services/api_service.dart';
import 'package:bicone/services/download_files.dart';
import 'package:bicone/services/download_service.dart';
import 'package:bicone/services/notification_service.dart';
import 'package:bicone/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Storage extends StorageService {
  _Storage(this.downloadPath, this.videos);

  @override
  final String downloadPath;

  @override
  final List<VideoItem> videos;

  @override
  Future<void> updateVideoStatus(
    String bvid,
    DownloadStatus status, {
    double? progress,
    String? localPath,
    int? fileSize,
  }) async {
    final video = videos.firstWhere((v) => v.bvid == bvid);
    video.downloadStatus = status;
    if (localPath != null) video.localPath = localPath;
  }
}

VideoItem _video(String id, {String? path, String title = '同名视频'}) => VideoItem(
  bvid: id,
  title: title,
  author: 'UP',
  authorMid: 42,
  localPath: path,
  downloadStatus: path == null
      ? DownloadStatus.paused
      : DownloadStatus.completed,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(
    () async => root = await Directory.systemTemp.createTemp('bicone-test'),
  );
  tearDown(() async => root.delete(recursive: true));

  DownloadFiles files(String id, {int author = 42, bool mobile = false}) {
    final dir = '${root.path}/$author';
    return DownloadFiles(
      downloadRoot: dir,
      tempRoot: mobile ? '${root.path}/mobile-tmp' : dir,
      bvid: id,
    );
  }

  test(
    'same title, case-sensitive BVIDs and shared mobile temp are isolated',
    () {
      final a = files('BV1a', mobile: true);
      final b = files('BV1A', mobile: true);
      expect(a.outputPath.toLowerCase(), isNot(b.outputPath.toLowerCase()));
      expect(a.coverPath('.jpg'), isNot(b.coverPath('.jpg')));
      expect(a.videoPath.toLowerCase(), isNot(b.videoPath.toLowerCase()));
      expect(a.audioPath, isNot(b.audioPath));
      expect(
        a.videoPath,
        isNot(files('BV2b', author: 43, mobile: true).videoPath),
      );
    },
  );

  test(
    'both download orders preserve different file and cover bytes',
    () async {
      final a = files('BV1a');
      final b = files('BV2b');
      for (final order in [
        [a, b],
        [b, a],
      ]) {
        for (final job in order) {
          await job.prepare();
          await File(job.outputPath).writeAsString(job.basename);
          await File(job.coverPath('.jpg')).writeAsString(job.basename);
        }
        expect(await File(a.outputPath).readAsString(), 'BV1a');
        expect(await File(b.outputPath).readAsString(), 'BV2b');
        expect(await File(a.coverPath('.jpg')).readAsString(), 'BV1a');
        expect(await File(b.coverPath('.jpg')).readAsString(), 'BV2b');
      }
    },
  );

  test(
    'cancel and delete a same-title item preserve the other download',
    () async {
      final a = files('BV1a');
      final b = files('BV2b');
      await a.prepare();
      await b.prepare();
      await File(a.outputPath).writeAsString('A');
      await File(a.coverPath('.jpg')).writeAsString('cover A');
      await File(b.videoPath).writeAsString('B partial');
      await File('${b.audioPath}.seg12').writeAsString('segment B');
      final first = _video('BV1a', path: a.outputPath);
      final second = _video('BV2b');
      final storage = _Storage(root.path, [first, second]);
      final service = DownloadService(
        ApiService(storage),
        storage,
        NotificationService(),
      );

      await service.cancelDownload(second.bvid);
      expect(await File(b.videoPath).exists(), isFalse);
      expect(await File('${b.audioPath}.seg12').exists(), isFalse);
      expect(await File(a.outputPath).readAsString(), 'A');
      expect(await File(a.coverPath('.jpg')).readAsString(), 'cover A');

      await b.prepare();
      await File(b.outputPath).writeAsString('B');
      await File(b.coverPath('.jpg')).writeAsString('cover B');
      second.localPath = b.outputPath;
      second.downloadStatus = DownloadStatus.completed;
      await service.deleteVideoFiles(second);
      expect(await File(b.outputPath).exists(), isFalse);
      expect(await File(b.coverPath('.jpg')).exists(), isFalse);
      expect(await File(a.outputPath).readAsString(), 'A');
      expect(await File(a.coverPath('.jpg')).readAsString(), 'cover A');
      service.dispose();
    },
  );

  test(
    'legacy shared file survives cancellation and deletion of one card',
    () async {
      final dir = await Directory('${root.path}/42').create();
      final video = File('${dir.path}/同名视频.mp4');
      final cover = File('${dir.path}/同名视频.jpg');
      final partial = File('${dir.path}/同名视频.video.m4s');
      await video.writeAsString('surviving legacy bytes');
      await cover.writeAsString('legacy cover');
      await partial.writeAsString('unknown owner');
      final a = _video('BV1a', path: video.path);
      final b = _video('BV2b', path: video.path);
      final storage = _Storage(root.path, [a, b]);
      final service = DownloadService(
        ApiService(storage),
        storage,
        NotificationService(),
      );

      await service.cancelDownload(b.bvid);
      await service.deleteVideoFiles(b);
      expect(await video.readAsString(), 'surviving legacy bytes');
      expect(await cover.exists(), isTrue);
      expect(await partial.exists(), isTrue);

      // A re-download writes into the new namespace, never reuses legacy bytes.
      final newFiles = files(b.bvid);
      await newFiles.prepare();
      await File(newFiles.outputPath).writeAsString('correct B');
      expect(await video.readAsString(), 'surviving legacy bytes');
      expect(await File(newFiles.outputPath).readAsString(), 'correct B');
      service.dispose();
    },
  );

  test(
    'unique recorded legacy file and its cover can still be deleted',
    () async {
      final dir = await Directory('${root.path}/42').create();
      final file = File('${dir.path}/old title.mp4');
      final cover = File('${dir.path}/old title.png');
      await file.writeAsString('old');
      await cover.writeAsString('cover');
      final a = _video('BV1a', title: 'renamed', path: file.path);
      await DownloadFiles.deleteSavedVideo(a, [a]);
      expect(await file.exists(), isFalse);
      expect(await cover.exists(), isFalse);
    },
  );
}
