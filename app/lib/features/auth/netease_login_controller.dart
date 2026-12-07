import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/netease/netease_client.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../data/sources/netease/netease_source.dart';
import '../../data/storage/netease_auth_store.dart';
import '../profile/netease_account_profile.dart';
import '../profile/source_library_controller.dart';
import '../settings/settings_controller.dart';
import 'package:overtone/l10n/l10n.dart';

/// 网易扫码登录的二维码阶段（与酷狗 [QrPhase] 分开，避免两套登录串状态）。
enum NeteaseQrPhase { idle, loading, waiting, scanned, expired, success, error }

class NeteaseLoginState {
  const NeteaseLoginState({
    this.phase = NeteaseQrPhase.idle,
    this.qrContentUrl = '',
    this.account,
    this.errorMessage = '',
    this.smsSending = false,
    this.smsSent = false,
  });

  final NeteaseQrPhase phase;
  final String qrContentUrl;
  final LoginAccount? account;
  final String errorMessage;

  /// 验证码请求/登录进行中（手机号登录用）。
  final bool smsSending;

  /// 本次会话已发过验证码（控制「已发送」提示与按钮可用性）。
  final bool smsSent;

  bool get isLogged => account != null;

  /// [account] 为 null 表示「不变」；登出请直接构造 [NeteaseLoginState]。
  NeteaseLoginState copyWith({
    NeteaseQrPhase? phase,
    String? qrContentUrl,
    LoginAccount? account,
    String? errorMessage,
    bool? smsSending,
    bool? smsSent,
  }) {
    return NeteaseLoginState(
      phase: phase ?? this.phase,
      qrContentUrl: qrContentUrl ?? this.qrContentUrl,
      account: account ?? this.account,
      errorMessage: errorMessage ?? this.errorMessage,
      smsSending: smsSending ?? this.smsSending,
      smsSent: smsSent ?? this.smsSent,
    );
  }
}

/// 网易云扫码登录状态机。
///
/// 与 [AuthController]（酷狗）同构：`_qrGeneration` 防串号 + [Timer] 轮询。
/// 轮询间隔 2s（Neri 用 1s，但扫码是人工操作，2s 足够且更省风控额度）。
class NeteaseLoginController extends Notifier<NeteaseLoginState> {
  Timer? _timer;
  int _generation = 0;

  /// 连续被服务端拒（8821）的次数。
  ///
  /// 实测（2026-11-29 真实探针）：同一条扫码链路 `type:1/3`、完整头 + chainId
  /// 均回 801「等待扫码」，说明链路本身可用；8821 是短时间反复建码/高频轮询
  /// 触发的风控。故前两次只退避，不把 UI 打成错误态。
  int _rejectStreak = 0;
  DateTime? _backoffUntil;
  LoginQrSession? _session;
  bool _disposed = false;

  @override
  NeteaseLoginState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      _stopPolling();
    });
    // 首次创建时回填已恢复的登录态；游客态 currentAccount() 直接返回 null，
    // 不发请求。microtask 确保晚于 build() 返回再写 state。
    Future.microtask(refreshAccount);
    return const NeteaseLoginState();
  }

  DeviceLoginSource get _source => ref.read(neteaseLoginSourceProvider);

  /// 进页初始化：先回填账号，未登录才拉二维码（已登录不重复扫码）。
  Future<void> bootstrap() async {
    await refreshAccount();
    if (!state.isLogged) await startQr();
  }

  /// 拉二维码并开始轮询。重复调用会作废旧会话。
  Future<void> startQr() async {
    final gen = ++_generation;
    _stopPolling();
    _rejectStreak = 0;
    _backoffUntil = null;
    state = const NeteaseLoginState(phase: NeteaseQrPhase.loading);
    try {
      final session = await _source.createLoginQr();
      if (gen != _generation) return;
      _session = session;
      state = state.copyWith(
        phase: NeteaseQrPhase.waiting,
        qrContentUrl: session.qrContent,
      );
      _timer = Timer.periodic(
        ref.read(neteaseLoginPollIntervalProvider),
        (_) => _poll(gen),
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(
        phase: NeteaseQrPhase.error,
        errorMessage: _msg(e),
      );
    }
  }

  Future<void> _poll(int gen) async {
    final session = _session;
    if (session == null || gen != _generation) return;
    // 风控退避窗口内不发请求（定时器继续跑，到点自然恢复）。
    final backoff = _backoffUntil;
    if (backoff != null && DateTime.now().isBefore(backoff)) return;
    final LoginQrPoll poll;
    try {
      poll = await _source.pollLoginQr(session);
    } catch (_) {
      return; // 单次失败不打断轮询，下一拍再试。
    }
    if (gen != _generation) return;
    if (poll.status != LoginQrStatus.rejected) {
      _rejectStreak = 0;
      _backoffUntil = null;
    }
    switch (poll.status) {
      case LoginQrStatus.waiting:
        state = state.copyWith(phase: NeteaseQrPhase.waiting);
      case LoginQrStatus.scanned:
        state = state.copyWith(phase: NeteaseQrPhase.scanned);
      case LoginQrStatus.expired:
        _stopPolling();
        state = state.copyWith(phase: NeteaseQrPhase.expired);
      case LoginQrStatus.confirmed:
        _stopPolling();
        await _onConfirmed(gen);
      case LoginQrStatus.rejected:
        _rejectStreak++;
        if (_rejectStreak < 3) {
          // 偶发风控：退避 10 秒继续等，不把 UI 打成错误态。
          _backoffUntil = DateTime.now().add(const Duration(seconds: 10));
          return;
        }
        // 连续三次被拒：停下来报错，并把服务端原话交给 UI。
        _stopPolling();
        state = state.copyWith(
          phase: NeteaseQrPhase.error,
          errorMessage: poll.message.isNotEmpty
              ? poll.message
              : l10n.erWeiMaJiaZaiShiBai,
        );
      case LoginQrStatus.unknown:
        break; // 未知码静默重试。
    }
  }

  Future<void> _onConfirmed(int gen) async {
    // 803 后 cookie 已在客户端内存里，这里落盘 + 确认账号。
    var persistenceError = '';
    try {
      await NeteaseAuthStore.save(
        neteaseClient,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      persistenceError = l10n.yiDengLuDanAnQuanCunChuBuKeYongBenCiDengLuWuFaBa_2;
    }
    LoginAccount? account;
    try {
      account = await _source.currentAccount();
    } catch (_) {
      account = null;
    }
    if (gen != _generation) return;
    state = state.copyWith(
      phase: account == null ? NeteaseQrPhase.error : NeteaseQrPhase.success,
      account: account,
      errorMessage: account == null
          ? l10n.dengLuZhuangTaiQueRenShiBaiQingChongShi
          : persistenceError,
    );
    // 登录成功：网易云音源需登录才生效，扫码确认后自动并入启用集。
    if (account != null) {
      // 登录前 sourceLibraryProvider(netease) 可能残留「未登录」失败态，
      // 失效化让跳回「我的」时重新拉取（与酷狗 / B 站登录同口径）。
      ref.invalidate(sourceLibraryProvider(MusicPlatform.netease));
      await ref
          .read(settingsControllerProvider.notifier)
          .setNeteaseAccess(true);
    }
  }

  /// 读取当前登录账号（启动恢复后 / 进入设置页时调用）。
  // ── 手机号 + 短信验证码登录（扫码被 8821 拒掉时的可用路径） ──

  /// 发送短信验证码。
  Future<bool> sendSmsCode(String phone) async {
    if (state.smsSending) return false;
    state = state.copyWith(smsSending: true, errorMessage: '');
    try {
      await ref.read(neteaseAccountSourceProvider).sendSmsCode(phone);
      if (_disposed) return false;
      state = state.copyWith(smsSending: false, smsSent: true);
      return true;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(smsSending: false, errorMessage: _msgOf(e));
      }
      return false;
    }
  }

  /// 用验证码登录；成功后与扫码共用「落盘 + 取账号 + 启用源」。
  Future<bool> loginBySms(String phone, String code) async {
    if (state.smsSending) return false;
    state = state.copyWith(smsSending: true, errorMessage: '');
    try {
      final ok = await ref
          .read(neteaseAccountSourceProvider)
          .loginWithSms(phone, code);
      if (!ok) {
        if (!_disposed) {
          state = state.copyWith(
            smsSending: false,
            errorMessage: l10n.dengLuZhuangTaiQueRenShiBaiQingChongShi,
          );
        }
        return false;
      }
      await _onConfirmed(_generation);
      if (!_disposed) state = state.copyWith(smsSending: false);
      return state.isLogged;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(smsSending: false, errorMessage: _msgOf(e));
      }
      return false;
    }
  }

  String _msgOf(Object e) {
    final s = e.toString().split('\n').first.trim();
    return s.isEmpty ? l10n.wangLuoYiChangShort : s;
  }

  Future<void> refreshAccount() async {
    final gen = _generation;
    LoginAccount? account;
    try {
      account = await _source.currentAccount();
    } catch (_) {
      account = null;
    }
    if (_disposed || gen != _generation) return;
    state = account == null
        ? const NeteaseLoginState()
        : NeteaseLoginState(phase: NeteaseQrPhase.success, account: account);
  }

  /// 退出登录：清客户端内存会话 + 本地落盘。
  Future<void> logout() async {
    _generation++;
    _stopPolling();
    await _source.logout();
    var error = '';
    try {
      await NeteaseAuthStore.clear().timeout(const Duration(seconds: 8));
    } catch (_) {
      error = l10n.yiTuiChuDengLuAnQuanCunChuQingLiWeiWanChengQingJ;
    }
    if (_disposed) return;
    state = NeteaseLoginState(errorMessage: error);
    // 退出登录：网易云音源随登录态失效，移出启用集（含默认源回退）。
    await ref.read(settingsControllerProvider.notifier).setNeteaseAccess(false);
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  String _msg(Object e) {
    final s = e.toString().split('\n').first.trim();
    return s.isEmpty ? l10n.wangLuoYiChangShort : s;
  }
}

/// 扫码登录使用的音源（默认全局网易源；测试覆盖成假源）。
final neteaseLoginSourceProvider = Provider<DeviceLoginSource>(
  (ref) => neteaseSource,
);

/// 扫码轮询间隔（测试覆盖成更小值以加速）。
final neteaseLoginPollIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

final neteaseLoginControllerProvider =
    NotifierProvider<NeteaseLoginController, NeteaseLoginState>(
      NeteaseLoginController.new,
    );
