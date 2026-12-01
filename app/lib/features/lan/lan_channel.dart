import 'package:flutter/services.dart';

/// `overtone/lan_audio` 通道单例：Dart 调原生 + 原生事件回推（duration/position/
/// playing/completed/error）。所有 LAN 相关 Dart 消费方（会话、LanPlayerPort）都挂这里。
class LanChannel {
  LanChannel._() {
    _ch.setMethodCallHandler((call) async {
      for (final l in List.of(_listeners)) {
        l(call.method, call.arguments);
      }
    });
  }

  static final LanChannel instance = LanChannel._();

  final MethodChannel _ch = const MethodChannel('overtone/lan_audio');
  final Set<void Function(String method, dynamic args)> _listeners = {};

  void addListener(void Function(String method, dynamic args) listener) =>
      _listeners.add(listener);

  void removeListener(void Function(String method, dynamic args) listener) =>
      _listeners.remove(listener);

  Future<T?> invoke<T>(String method, [dynamic args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on PlatformException {
      rethrow;
    } catch (_) {
      return null;
    }
  }
}
