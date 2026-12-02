import 'package:audio_service/audio_service.dart';
import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';
import 'package:flutter/material.dart';

import '../../core/diagnostics/crash_log.dart';
import '../../core/platform.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import 'audio_service_handler.dart';
import 'package:overtone/l10n/l10n.dart';

/// 系统媒体会话的配置。通知色跟着当前主题色走：换主题色时通知栏 / 锁屏
/// 媒体卡的小图标着色不能还是上一套颜色。
AudioServiceConfig mediaSessionConfig({
  required Brightness brightness,
  required OvertoneAccent accent,
}) => AudioServiceConfig(
  androidNotificationChannelId: 'com.kugo.player',
  androidNotificationChannelName: l10n.fanYinBoFang,
  androidNotificationOngoing: true,
  androidStopForegroundOnPause: true,
  notificationColor: overtonePaletteFor(brightness, accent: accent).primary,
  // Monochrome white icon: needed for the seek bar to render on some
  // Android builds / head units (see audio_service docs).
  androidNotificationIcon: 'drawable/ic_stat_music',
);

/// 运行中切主题色 / 深浅色后补发一次配置。
///
/// audio_service 只允许 `init` 一次，好在 Android 侧的 `configure` 可以重复调：
/// 它会换掉内存里的 config（并写回 SharedPreferences）。但通知只在「内容变化」
/// 时重建，所以补发完还要把当前曲目再推一遍，让原生立刻按新颜色重画通知。
Future<void> pushMediaNotificationAccent(
  Brightness brightness,
  OvertoneAccent accent,
) async {
  if (!hasSystemMediaSession) return;
  final config = mediaSessionConfig(brightness: brightness, accent: accent);
  try {
    await AudioServicePlatform.instance.configure(
      ConfigureRequest(config: _configMessage(config)),
    );
    final handler = _handler;
    final item = handler?.mediaItem.value;
    if (handler != null && item != null) {
      // 同一条曲目重发：原生侧 setMetadata 会无条件 post 一次 updateNotification，
      // 于是通知按新的 config.notificationColor 重建。
      handler.mediaItem.add(item);
    }
  } catch (error, stack) {
    CrashLog.onPlatformError(error, stack);
  }
}

OvertoneAudioHandler? _handler;

/// 启动时把媒体会话 handler 记下来，供上面补发配置后触发通知重建。
void bindMediaSessionHandler(OvertoneAudioHandler handler) =>
    _handler = handler;

AudioServiceConfigMessage _configMessage(AudioServiceConfig config) =>
    AudioServiceConfigMessage(
      androidResumeOnClick: config.androidResumeOnClick,
      androidNotificationChannelId: config.androidNotificationChannelId,
      androidNotificationChannelName: config.androidNotificationChannelName,
      androidNotificationChannelDescription:
          config.androidNotificationChannelDescription,
      notificationColor: config.notificationColor,
      androidNotificationIcon: config.androidNotificationIcon,
      androidShowNotificationBadge: config.androidShowNotificationBadge,
      androidNotificationClickStartsActivity:
          config.androidNotificationClickStartsActivity,
      androidNotificationOngoing: config.androidNotificationOngoing,
      androidStopForegroundOnPause: config.androidStopForegroundOnPause,
      artDownscaleWidth: config.artDownscaleWidth,
      artDownscaleHeight: config.artDownscaleHeight,
      fastForwardInterval: config.fastForwardInterval,
      rewindInterval: config.rewindInterval,
      preloadArtwork: config.preloadArtwork,
      androidBrowsableRootExtras: config.androidBrowsableRootExtras,
    );
