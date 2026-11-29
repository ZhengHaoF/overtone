import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_navigator.dart';
import '../../core/session/session_expiry_bus.dart';
import '../../core/source/music_platform.dart';
import '../profile/source_account.dart';
import '../profile/source_library_controller.dart';
import 'package:overtone/l10n/l10n.dart';

/// 根级「登录已过期」确认。
///
/// 挂在 [MaterialApp.builder] 里（见 `app.dart`），订阅
/// [sessionExpiryBus]：数据层发现「本地有 token、服务端说不认」时上报，
/// 这里串行弹窗，避免「我的」页并发拉歌单 + 我喜欢时弹两个。
///
/// 两个分支都会先清本地凭证：
/// - 取消 → 只清空，回到未登录引导；
/// - 重新登录 → 清空后跳对应源的登录页。
class SessionExpiryGate extends ConsumerStatefulWidget {
  const SessionExpiryGate({
    super.key,
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<SessionExpiryGate> createState() => _SessionExpiryGateState();
}

class _SessionExpiryGateState extends ConsumerState<SessionExpiryGate> {
  final _queue = <SessionExpiredNotice>[];
  StreamSubscription<SessionExpiredNotice>? _sub;
  bool _showing = false;

  /// 首帧前 overlay 尚未建好时的重试计数（按帧最多等约 320ms）。
  int _navigatorRetries = 0;

  @override
  void initState() {
    super.initState();
    _sub = sessionExpiryBus.stream.listen(_enqueue);
    // Gate 首帧前上报过的事件补进队列（bus 只保存在 pending 里）。
    sessionExpiryBus.pending.forEach((platform, message) {
      _enqueue(SessionExpiredNotice(platform: platform, message: message));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _enqueue(SessionExpiredNotice notice) {
    if (_queue.any((n) => n.platform == notice.platform)) return;
    _queue.add(notice);
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_showing) return;
    _showing = true;
    while (mounted && _queue.isNotEmpty) {
      final notice = _queue.removeAt(0);
      // builder 的 context 在 Navigator 之上，不能直接 showDialog；
      // 用根 Navigator 的 Overlay context（与 desktop_shell 的取值同源）。
      final dialogContext = overtoneNavigatorKey.currentState?.overlay?.context;
      if (dialogContext == null || !dialogContext.mounted) {
        // 首帧前 overlay 还没建好（启动早期上报 / 补发 pending）。
        // 放回队首，下一帧再试，避免把事件静默吃掉。
        if (_navigatorRetries++ < 20) {
          _queue.insert(0, notice);
          _showing = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_drain());
          });
          return;
        }
        _navigatorRetries = 0;
        sessionExpiryBus.resolve(notice.platform);
        continue;
      }
      _navigatorRetries = 0;
      final canRelogin = canLoginSource(notice.platform);
      final relogin =
          await showDialog<bool>(
            context: dialogContext,
            barrierDismissible: false,
            builder: (_) => _SessionExpiredDialog(
              platform: notice.platform,
              canRelogin: canRelogin,
            ),
          ) ??
          false;
      if (!mounted) break;
      // 无论重登还是取消都先清凭证：留着一枚服务端不认的 token 只会继续
      // 冒充「已登录」，让每个云端入口再撞一次 20017。
      await logoutSource(ref, notice.platform);
      if (!mounted) break;
      ref.read(sourceLibraryProvider(notice.platform).notifier).reset();
      sessionExpiryBus.resolve(notice.platform);
      if (relogin && canRelogin) {
        widget.router.push(loginRouteFor(notice.platform));
      }
    }
    _showing = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SessionExpiredDialog extends StatelessWidget {
  const _SessionExpiredDialog({
    required this.platform,
    required this.canRelogin,
  });

  final MusicPlatform platform;
  final bool canRelogin;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.dengLuYiGuoQi),
      content: Text(l.dengLuYiGuoQiZhengWen(platform.label)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(canRelogin ? l.quXiao : l.guanBi),
        ),
        if (canRelogin)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.chongXinDengLu),
          ),
      ],
    );
  }
}