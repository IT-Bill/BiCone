import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

/// macOS must keep a security-scoped bookmark to access a folder after restart.
class PlatformFiles {
  static const _mac = MethodChannel('cn.itbill.bicone/mac_files');

  static Future<String?> chooseDirectory({String? initialDirectory}) {
    if (Platform.isMacOS) {
      return _mac.invokeMethod<String>('chooseDirectory');
    }
    return FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择下载路径',
      initialDirectory: initialDirectory,
    );
  }

  static Future<String?> restoreMacDirectory() =>
      _mac.invokeMethod<String>('restoreDirectory');

  static Future<void> open(String path) async {
    if (Platform.isMacOS) {
      final opened = await _mac.invokeMethod<bool>('openFile', path);
      if (opened != true) throw FileSystemException('无法打开文件', path);
    } else {
      await OpenFilex.open(path);
    }
  }
}
