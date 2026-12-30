import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the Android side: installing APKs, saving files, sharing,
/// and the foreground service that keeps a build being watched alive.
class Native {
  static const MethodChannel _channel = MethodChannel('buildapp/native');

  static bool get supported => !kIsWeb && Platform.isAndroid;


  static Future<String?> pickZipFile() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('pickZip');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> canInstallPackages() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openInstallSettings() async {
    if (!supported) return;
    await _channel.invokeMethod('openInstallSettings');
  }

  static Future<String> installApk(String path) async {
    if (!supported) return 'التثبيت متاح على أندرويد بس.';
    final res = await _channel.invokeMethod<String>('installApk', {'path': path});
    return res ?? '';
  }

  static Future<String> saveToDownloads(String path, String name) async {
    if (!supported) return '';
    final res = await _channel
        .invokeMethod<String>('saveToDownloads', {'path': path, 'name': name});
    return res ?? '';
  }

  static Future<void> shareFile(String path, String name) async {
    if (!supported) return;
    await _channel.invokeMethod('shareFile', {'path': path, 'name': name});
  }

  static Future<void> startWatch(String title, String body) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('startWatch', {'title': title, 'body': body});
    } catch (_) {}
  }

  static Future<void> updateWatch(String title, String body) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('updateWatch', {'title': title, 'body': body});
    } catch (_) {}
  }

  static Future<void> prepareBackground() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('prepareBackground');
    } catch (_) {}
  }

  static Future<void> alert(String title, String body) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('alert', {'title': title, 'body': body});
    } catch (_) {}
  }

  static Future<void> stopWatch() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('stopWatch');
    } catch (_) {}
  }
}
