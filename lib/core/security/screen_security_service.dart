import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

/// Mengontrol `FLAG_SECURE` Android melalui MethodChannel native
/// untuk mencegah tangkapan layar dan pratinjau aplikasi di app switcher.
class ScreenSecurityService {
  ScreenSecurityService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel(AppConstants.screenSecurityChannel);

  final MethodChannel _channel;

  Future<void> enableSecureScreen() async {
    try {
      await _channel.invokeMethod<void>('setSecureFlag', <String, bool>{
        'enabled': true,
      });
    } on MissingPluginException {
      // Aman diabaikan pada lingkungan unit test non-Android
    } on PlatformException {
      // Jangan gagalkan alur UI utama
    }
  }

  Future<void> disableSecureScreen() async {
    try {
      await _channel.invokeMethod<void>('setSecureFlag', <String, bool>{
        'enabled': false,
      });
    } on MissingPluginException {
      // Aman diabaikan pada lingkungan unit test non-Android
    } on PlatformException {
      // Jangan gagalkan alur UI utama
    }
  }
}
