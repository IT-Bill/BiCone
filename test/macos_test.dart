import 'dart:io';

import 'package:bicone/services/platform_files.dart';
import 'package:bicone/services/update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('macOS', () {
    const channel = MethodChannel('cn.itbill.bicone/mac_files');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('selects and restores the download directory and opens a video', () async {
      const dir = '/Users/test/下载 文件夹';
      const video = '$dir/test.mp4';
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'openFile') return call.arguments == video;
        return dir;
      });
      expect(await PlatformFiles.chooseDirectory(), dir);
      expect(await PlatformFiles.restoreMacDirectory(), dir);
      await PlatformFiles.open(video);
      expect(calls, ['chooseDirectory', 'restoreDirectory', 'openFile']);
    });

    test('handles cancellation, unavailable folders and failed opens', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        return call.method == 'openFile' ? false : null;
      });
      expect(await PlatformFiles.chooseDirectory(), isNull);
      expect(await PlatformFiles.restoreMacDirectory(), isNull);
      await expectLater(PlatformFiles.open('/missing.mp4'), throwsA(isA<FileSystemException>()));
    });

    test('waits for the DMG when a GitHub release is still building', () {
      final result = UpdateService.resolveDownloadUrl(
        {'assets': [{'name': 'BiCone-0.3.16-unsigned.ipa'}]},
        UpdateSource.github,
        '0.3.16',
      );
      expect(result, isNull);
    });

    for (final source in UpdateSource.values) {
      test('selects the universal DMG from ${source.name}', () {
        const name = 'BiCone-0.3.16-macos-universal.dmg';
        final assets = [
          {'name': 'BiCone-0.3.16-unsigned.ipa'},
          {'name': name, 'browser_download_url': ''},
        ];
        final url = UpdateService.resolveDownloadUrl({'assets': assets}, source, '0.3.16');
        expect(url, 'https://${source.name}.com/IT-Bill/BiCone/releases/download/v0.3.16/$name');
      });
    }
  }, skip: !Platform.isMacOS);
}
