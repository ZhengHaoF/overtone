import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/api/kugou/kugou_client.dart';
import 'core/api/netease/netease_client.dart';
import 'core/api/network_log.dart';
import 'core/app_info.dart';
import 'core/diagnostics/crash_log.dart';
import 'core/diagnostics/startup_gate.dart';
import 'core/diagnostics/startup_services.dart';
import 'l10n/app_language.dart';
import 'core/platform.dart';
import 'core/desktop_capabilities.dart';
import 'core/theme/overtone_theme.dart';
import 'core/theme/overtone_tokens.dart';
import 'data/sources/sources.dart';
import 'data/sources/bili/bili_source.dart';
import 'data/storage/bili_auth_store.dart';
import 'data/storage/credential_store.dart';
import 'data/storage/netease_auth_store.dart';
import 'features/auth/auth_controller.dart';
import 'features/fm/fm_controller.dart';
import 'features/debug/network_log_provider.dart';
import 'features/desktop_lyric/android_overlay/android_overlay_bridge.dart';
import 'features/desktop_lyric/desktop_lyric_ipc.dart';
import 'features/desktop_lyric/lyric_window/lyric_window_app.dart';
import 'features/lan/lan_session.dart';
import 'features/player/audio_service_handler.dart';
import 'features/player/media_session_accent.dart';
import 'features/player/player_controller.dart';
import 'features/player/linux_media_bridge.dart';
import 'features/settings/settings_controller.dart';
import 'shared/tray/desktop_shell.dart';
import 'package:overtone/l10n/l10n.dart';

void main(List<String> args) {
  runZonedGuarded(() async {
    // Binding and every runApp call must share the same Zone.
    WidgetsFlutterBinding.ensureInitialized();
    await CrashLog.install();
    runApp(
      StartupGate(
        initialize: () => _bootApp(args),
        onError: (error, stack) {
          CrashLog.onPlatformError(error, stack);
        },
      ),
    );
  }, CrashLog.onPlatformError);
}

/// 原 main 内容，仅拆出来以便包进 [runZonedGuarded]。
Future<Widget> _bootApp(List<String> args) async {
  // 先把包版本读回来，「关于」等界面才能显示真实版本而不是写死的字符串。
  await AppInfo.load();

  // ── 桌面歌词独立进程分流：只承载歌词 UI，不做音频/托盘/数据源初始化 ──
  // 双进程（不再用 desktop_multi_window）：主窗 spawn 本 exe 并带上
  // `desktop_lyric --ipc-port=N`，两边走 TCP。见 桌面歌词接入方案.md §12。
  await DesktopCapabilities.initialize();
  if (isDesktopPlatform) {
    final lyricArgs = LyricIpc.isLyricProcessArgs(args);
    debugPrint(
      '[desktop_lyric] main args=$args lyric=$lyricArgs '
      'envPort=${Platform.environment[LyricIpc.envPort]}',
    );
    if (lyricArgs) {
      if (!supportsDesktopLyrics) {
        debugPrint('[desktop_lyric] unsupported backend; refusing lyric child');
        exit(64);
      }
      // 子进程不复用 SettingsController，语言直接从落盘值恢复。
      await restoreAppLanguage();
      return DesktopLyricApp(ipcPort: LyricIpc.portFromArgs(args));
    }
  }

  registerDefaultMusicSources();
  // 桌面端音频后端是 media_kit（libmpv），必须先初始化。
  // 移动端不加载 libmpv，不能调 —— 见 features/player/audio_engine.dart。
  if (isDesktopPlatform) MediaKit.ensureInitialized();
  // Larger in-memory decode cache; disk cache lives in CoverCache.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20; // 64 MB

  final container = ProviderContainer();
  try {
    final player = container.read(playerControllerProvider.notifier);

    // Load saved settings first so the very first frame already uses the theme
    // the user picked (no dark→light flash on launch).
    await container.read(settingsControllerProvider.notifier).ensureRestored();
    final settings = container.read(settingsControllerProvider);
    final themeMode = settings.materialThemeMode;
    final initialBrightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
    applyOvertoneSystemUi(initialBrightness);

    // 手机-车机 LAN 音频互联（docs/14）：控制通道 WS 9527 + 原生音频 9528。
    // 仅移动端起服务；失败不影响启动。
    if (!isDesktopPlatform) {
      unawaited(container.read(lanSessionProvider.notifier).start());
    }

    // 跟随系统深浅色时，系统切暗/切亮不会改设置，得自己盯着通知系统色。
    WidgetsBinding.instance.addObserver(_SystemBrightnessObserver(container));

    // Pipe Dio interceptor logs into Riverpod network log list.
    void sink(NetworkLog log) {
      container.read(networkLogProvider.notifier).addLog(log);
    }

    NetworkLogHub.bind(sink);
    kugouClient.setLogSink(sink);

    // Restore login session (and device mid) BEFORE any play-url resolve.
    final credentialWarnings = <String>[];
    final auth = container.read(authControllerProvider.notifier);
    await auth.ensureReady().timeout(
      const Duration(seconds: 8),
      onTimeout: auth.abandonPendingRestore,
    );
    if (container.read(authControllerProvider).errorMessage.isNotEmpty) {
      credentialWarnings.add(l10n.kuGouDengLuHuiFu);
    }

    // 网易云登录态：把上次落盘的 cookie 灌回共享客户端，否则重启即掉登录。
    var neteaseLogged = false;
    try {
      neteaseLogged = await NeteaseAuthStore.restoreInto(
        neteaseClient,
      ).timeout(const Duration(seconds: 8));
    } catch (error, stack) {
      credentialWarnings.add(l10n.wangYiYunDengLuHuiFu);
      CredentialStore.invalidateRestore('netease.auth.v1');
      CrashLog.onPlatformError(error, stack);
      neteaseClient.clearLogin();
    }
    try {
      await BiliAuthStore.restoreInto(
        biliSource.client,
      ).timeout(const Duration(seconds: 8));
    } catch (error, stack) {
      credentialWarnings.add(l10n.bZhanDengLuHuiFu);
      CredentialStore.invalidateRestore(BiliAuthStore.key);
      CrashLog.onPlatformError(error, stack);
      biliSource.client.clearCookies();
    }

    // 网易云音源需登录才生效：未登录时把它从启用集清掉（旧数据 / 默认全集都可能
    // 带着它）。已登录方向**不动**——保留用户在登录态下对网易云的手动停用；
    // 只有「登录事件」才会重新并入（见 NeteaseLoginController._onConfirmed）。
    if (!neteaseLogged) {
      await container
          .read(settingsControllerProvider.notifier)
          .setNeteaseAccess(false);
    }

    await player.restoreOrSeed();
    return StartupServices(
      initialWarnings: credentialWarnings,
      onError: (error, stack) {
        CrashLog.onPlatformError(error, stack);
      },
      services: {
        '系统媒体会话': () =>
            _startMediaSession(player, initialBrightness, settings.accent),
        'FM 偏好': () =>
            container.read(fmControllerProvider.notifier).restorePreferences(),
        '桌面托盘与歌词': () async {
          await DesktopShell.boot(container);
        },
        'Android 悬浮歌词': () async {
          await AndroidLyricBridge.boot(container);
        },
      },
      child: UncontrolledProviderScope(
        container: container,
        child: const OvertoneApp(),
      ),
    );
  } catch (_) {
    NetworkLogHub.bind(null);
    kugouClient.setLogSink(null);
    container.dispose();
    rethrow;
  }
}

Future<void> _startMediaSession(
  PlayerController player,
  Brightness initialBrightness,
  OvertoneAccent accent,
) async {
  // The nullable bridge allows playback even if the system session fails.
  if (hasSystemMediaSession) {
    // Audio attributes + audio focus. Without this the app may not be treated as
    // the active media player, and some car head units then show no progress bar.
    // audio_session 无 Windows 实现，只在支持的平台配置。
    if (hasAudioFocusSession) {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    }

    final handler = await AudioService.init<OvertoneAudioHandler>(
      builder: () => OvertoneAudioHandler(player),
      config: mediaSessionConfig(brightness: initialBrightness, accent: accent),
    );
    bindMediaSessionHandler(handler);
    player.attachBridge(handler);
  }
  if (hasLinuxSessionBus) {
    final bridge = await LinuxMediaBridge.start(
      LinuxMediaActions.player(player),
    );
    if (bridge != null) player.attachBridge(bridge);
  }
}

/// 「跟随系统」外观下，系统深浅色变化不会触发设置变更，但媒体通知的着色
/// 也得跟着换（浅色变体比深色变体亮一档）。
class _SystemBrightnessObserver with WidgetsBindingObserver {
  _SystemBrightnessObserver(this.container);

  final ProviderContainer container;

  @override
  void didChangePlatformBrightness() {
    final settings = container.read(settingsControllerProvider);
    if (settings.materialThemeMode != ThemeMode.system) return;
    unawaited(
      pushMediaNotificationAccent(
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
        settings.accent,
      ),
    );
  }
}
