import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/capabilities.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/core/source/music_source.dart';
import 'package:overtone/core/source/registry.dart';
import 'package:overtone/data/repositories/login_repository.dart';
import 'package:overtone/data/storage/device_identity.dart';
import 'package:overtone/features/auth/auth_controller.dart';
import 'package:overtone/features/auth/auth_token_holder.dart';
import 'package:overtone/features/auth/netease_login_controller.dart';
import 'package:overtone/features/profile/source_library_controller.dart';
import 'package:overtone/features/profile/user_profile_detail.dart';
import 'package:overtone/features/settings/settings_controller.dart';

import 'fakes/fake_device_login_source.dart';
import 'fakes/fake_music_source.dart';

/// 回归：**登录成功后，「我的歌单」必须自动刷新掉登录前残留的
/// 「未登录」错误态**（用户报告：酷狗扫码登录跳回「我的」后，
/// 歌单区仍显示"酷狗未登录"，要人工点一下刷新按钮才出来）。
///
/// 现场还原（两条链路都走真实登录接缝）：
/// 1. 未登录时访问「我的」→ sourceLibraryProvider(platform) 首次拉取抛
///    LoginRequired → `loaded=true` + `error`（UI 显示"酷狗未登录"）；
/// 2. 扫码登录成功（酷狗：[AuthController] 的 `_completeLogin` 接缝；
///    网易：[NeteaseLoginController] 的 `_onConfirmed` 接缝）；
/// 3. 跳回「我的」→ ProfilePage.initState 再次调用**非 force**
///    `loadPlaylists()`（与手动刷新按钮的 `force: true` 相对）。
///
/// 期望：登录事件把带错误态的 provider 失效化，跳回后看到真实歌单。

/// 酷狗假仓库：只脚本化短信登录路径（与扫码共用 `_completeLogin` 接缝）。
class _FakeLoginRepository extends LoginRepository {
  _FakeLoginRepository() : super(dio: Dio());

  LoginSession? smsSession;
  MyProfile? myInfo;

  @override
  Future<LoginSession?> loginWithSms({
    required String mobile,
    required String code,
    String userid = '',
  }) async =>
      smsSession;

  @override
  Future<MyProfile?> fetchMyInfo({
    required String token,
    required String userId,
    String t1 = '',
  }) async =>
      myInfo;
}

/// 酷狗假音源：登录态跟随 [AuthTokenHolder]（与真实 kugou_source 一致），
/// 未登录时拉云端资料库抛 LoginRequired。
class _TokenAwareKugouSource extends FakeMusicSource {
  _TokenAwareKugouSource();

  void _requireLogin() {
    if (!AuthTokenHolder.instance.hasToken) {
      throw LoginRequired('酷狗未登录，无法读取云端资料库');
    }
  }

  @override
  bool get isLoggedIn => AuthTokenHolder.instance.hasToken;

  @override
  Future<UserPlaylistsPage> userPlaylists({
    int offset = 0,
    int limit = 1000,
  }) async {
    _requireLogin();
    return libraryPage;
  }

  @override
  Future<LikedTracksResult> likedTracks() async {
    _requireLogin();
    return LikedTracksResult(tracks: liked);
  }
}

/// 通用假音源：登录态由 [gate] 决定（网易云测试用 settings 的启用集判断）。
class _GatedSource extends FakeMusicSource {
  _GatedSource(MusicPlatform platform, this.gate) : super(platform: platform);

  final bool Function() gate;

  void _requireLogin() {
    if (!gate()) throw LoginRequired('未登录，无法读取云端资料库');
  }

  @override
  bool get isLoggedIn => gate();

  @override
  Future<UserPlaylistsPage> userPlaylists({
    int offset = 0,
    int limit = 1000,
  }) async {
    _requireLogin();
    return libraryPage;
  }

  @override
  Future<LikedTracksResult> likedTracks() async {
    _requireLogin();
    return LikedTracksResult(tracks: liked);
  }
}

const _seededPage = UserPlaylistsPage(
  created: [
    PlaylistBrief(
      id: 'p1',
      name: '云端自建歌单',
      coverUrl: '',
      trackCount: 3,
    ),
  ],
);

/// 等 [test] 成立，最多 10s（同 netease_login_test 的做法）。
/// 全量并发跑时 isolate 抢核，20ms 轮询会被拉长；条件成立即提前退出，
/// 健康路径毫秒级返回，只是把负载下的容错上限放宽。
Future<void> _waitFor(bool Function() test) async {
  for (var i = 0; i < 500 && !test(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    AuthTokenHolder.instance.clear();
    // 预置「设备已注册」，避免 DeviceIdentity.ensure() 打真实网络（同
    // auth_controller_test 的做法）。
    SharedPreferences.setMockInitialValues(const {
      'kugo_device_dfid': 'test-dfid',
      'kugo_device_guid': 'test-guid',
      'kugo_device_mid': 'test-mid',
      'kugo_device_dev': 'overtoneFlutter',
      'kugo_device_dfid_registered': true,
    });
    await DeviceIdentity.reset();
  });

  test('酷狗登录成功 → 资料库残留的未登录错误态被自动刷新（非 force 口径）',
      () async {
    final source = _TokenAwareKugouSource()..libraryPage = _seededPage;
    musicSourceRegistry = MusicSourceRegistry([source]);

    final repo = _FakeLoginRepository()
      ..smsSession = const LoginSession(
        userId: '12345',
        token: 'tok-abc',
        nickname: 'ZHF',
      );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => AuthController(repository: repo),
        ),
      ],
    );
    addTearDown(container.dispose);
    final auth = container.read(authControllerProvider.notifier);
    await auth.ensureReady();

    // --- 登录前：访问过「我的」，首次拉取失败 → loaded + error 残留 ---
    await container
        .read(sourceLibraryProvider(MusicPlatform.kugou).notifier)
        .loadPlaylists();
    final before = container.read(sourceLibraryProvider(MusicPlatform.kugou));
    expect(before.loaded, isTrue, reason: '失败也被记为 loaded（现状如此）');
    expect(before.error, isNotEmpty, reason: '登录前应残留未登录错误');

    // --- 登录成功（QR / SMS / 密码共用的 _completeLogin 接缝） ---
    final ok = await auth.loginWithSms(phone: '13800138000', code: '1234');
    expect(ok, isTrue);
    expect(AuthTokenHolder.instance.hasToken, isTrue);

    // --- 跳回「我的」：ProfilePage.initState 的调用口径（非 force） ---
    await container
        .read(sourceLibraryProvider(MusicPlatform.kugou).notifier)
        .loadPlaylists();
    final after = container.read(sourceLibraryProvider(MusicPlatform.kugou));
    expect(
      after.createdPlaylists.map((p) => p.id),
      contains('p1'),
      reason: '登录后的非 force 拉取必须刷新掉登录前的失败态',
    );
    expect(after.error, isEmpty, reason: '已登录且取数成功，不应残留错误');
  });

  test('网易云扫码登录成功 → 资料库残留的未登录错误态被自动刷新', () async {
    bool Function() neteaseAccess = () => false;
    final source = _GatedSource(MusicPlatform.netease, () => neteaseAccess())
      ..libraryPage = _seededPage;
    musicSourceRegistry = MusicSourceRegistry([source]);

    final fake = FakeDeviceLoginSource()
      ..script.addAll([
        LoginQrStatus.waiting,
        LoginQrStatus.scanned,
        LoginQrStatus.confirmed,
      ])
      ..account = const LoginAccount(userId: '42', nickname: '小明');

    final container = ProviderContainer(
      overrides: [
        neteaseLoginSourceProvider.overrideWithValue(fake),
        neteaseLoginPollIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 1),
        ),
      ],
    );
    addTearDown(container.dispose);
    neteaseAccess = () => container
        .read(settingsControllerProvider)
        .enabledSources
        .contains(MusicPlatform.netease);

    // --- 登录前：资料库残留未登录错误态 ---
    await container
        .read(sourceLibraryProvider(MusicPlatform.netease).notifier)
        .loadPlaylists();
    final before = container.read(
      sourceLibraryProvider(MusicPlatform.netease),
    );
    expect(before.loaded, isTrue);
    expect(before.error, isNotEmpty);

    // --- 扫码登录成功（_onConfirmed 接缝） ---
    await container.read(neteaseLoginControllerProvider.notifier).startQr();
    await _waitFor(
      () => container.read(neteaseLoginControllerProvider).phase ==
          NeteaseQrPhase.success,
    );
    expect(neteaseAccess(), isTrue, reason: '登录成功后网易云并入启用集');

    // --- 跳回「我的」：ProfilePage.initState 的调用口径（非 force） ---
    await container
        .read(sourceLibraryProvider(MusicPlatform.netease).notifier)
        .loadPlaylists();
    final after = container.read(
      sourceLibraryProvider(MusicPlatform.netease),
    );
    expect(
      after.createdPlaylists.map((p) => p.id),
      contains('p1'),
      reason: '登录后的非 force 拉取必须刷新掉登录前的失败态',
    );
    expect(after.error, isEmpty);
  });
}
