import 'dart:async';

import 'package:flutter/gestures.dart'
    show MultitouchDragStrategy, PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemNavigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/app_navigator.dart';
import 'core/models/track.dart' show PlaylistBrief;
import 'core/platform.dart';
import 'core/source/music_platform.dart';
import 'core/theme/overtone_theme.dart';
import 'features/album/album_detail_page.dart';
import 'features/artist/artist_detail_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/bili_login_page.dart';
import 'features/auth/netease_login_page.dart';
import 'features/auth/session_expiry_gate.dart';
import 'features/cloud/cloud_page.dart';
import 'features/discovery/discovery_page.dart';
import 'features/explore/explore_page.dart';
import 'features/fm/fm_page.dart';
import 'features/history/history_page.dart';
import 'features/likes/likes_page.dart';
import 'features/mv/mv_mini_window.dart';
import 'features/mv/mv_player_page.dart';
import 'features/player/full_player_page.dart';
import 'features/player/media_session_accent.dart';
import 'features/player/player_error_prompt.dart';
import 'features/playlist/playlist_detail_page.dart';
import 'features/profile/profile_detail_page.dart';
import 'features/profile/profile_page.dart';
import 'features/rank/rank_list_page.dart';
import 'features/recommend/daily_recommend_page.dart';
import 'features/recommend/recommend_hub_page.dart';
import 'features/search/search_page.dart';
import 'features/settings/settings_controller.dart';
import 'features/settings/settings_page.dart';
import 'features/song/song_detail_page.dart';
import 'features/ui_demo/liquid_glass_demo_page.dart';
import 'features/ui_demo/rhine_demo_page.dart';
import 'l10n/app_language.dart';
import 'l10n/app_localizations.dart';
import 'l10n/l10n.dart';
import 'shared/shell/root_shell.dart';
import 'shared/widgets/archive_skin_scope.dart';

/// 桌面端不画 Material 滚动条：滚轮/拖拽已经够用，竖条会占掉内容右缘，
/// 还把横排的边缘渐隐顶到里面去。
///
/// **必须同时压住 `copyWith`**：框架 `ScrollBehavior.copyWith` 的
/// `scrollbars` 参数默认是 `true`，谁在子树里 `copyWith(dragDevices: …)`
/// 都会把关掉的滚动条重新包回来（`_WrappedScrollBehavior` 见 true 就调
/// delegate.buildScrollbar）。
class _NoScrollbarScrollBehavior extends ScrollBehavior {
  const _NoScrollbarScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollBehavior copyWith({
    bool? scrollbars,
    bool? overscroll,
    Set<PointerDeviceKind>? dragDevices,
    MultitouchDragStrategy? multitouchDragStrategy,
    Set<LogicalKeyboardKey>? pointerAxisModifiers,
    ScrollPhysics? physics,
    TargetPlatform? platform,
    ScrollViewKeyboardDismissBehavior? keyboardDismissBehavior,
  }) {
    return super.copyWith(
      scrollbars: false,
      overscroll: overscroll,
      dragDevices: dragDevices,
      multitouchDragStrategy: multitouchDragStrategy,
      pointerAxisModifiers: pointerAxisModifiers,
      physics: physics,
      platform: platform,
      keyboardDismissBehavior: keyboardDismissBehavior,
    );
  }
}

/// Center scale + fade for lyrics route; Hero still runs on cover tags.
Widget _lyricsRouteTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final curved = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: curved,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.82, end: 1.0).animate(curved),
      alignment: Alignment.center,
      child: child,
    ),
  );
}

final _routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: overtoneNavigatorKey,
    // 技术验证页用 `--dart-define=OVERTONE_ROUTE=/rhine-demo` 直达，
    // 不占用任何正式入口；未给时行为与之前完全一致。
    initialLocation: const String.fromEnvironment('OVERTONE_ROUTE').isEmpty
        ? '/explore'
        : const String.fromEnvironment('OVERTONE_ROUTE'),
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == '/home' || path == '/') return '/explore';
      return null;
    },
    routes: [
      // Rhine 风格技术验证页（顶级路由，不进 shell）。
      // `?reveal=0..1` 把详情页的解密揭示冻在给定进度，方便逐帧比对。
      GoRoute(
        path: '/rhine-demo',
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: RhineDemoPage(
            frozenReveal: double.tryParse(
              state.uri.queryParameters['reveal'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/liquid-glass-demo',
        pageBuilder: (context, state) =>
            const MaterialPage(child: LiquidGlassDemoPage()),
      ),
      GoRoute(
        path: '/player',
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          // 皮肤由根作用域统一提供。
          child: const FullPlayerPage(),
        ),
      ),
      GoRoute(
        path: '/player/lyrics',
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: _lyricsRouteTransition,
          child: const PlayerLyricsPage(),
        ),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) =>
            const MaterialPage(fullscreenDialog: true, child: LoginPage()),
      ),
      // MV 播放页：顶级路由（同 /song，见下方 pageKey 注释）。
      GoRoute(
        path: '/mv',
        pageBuilder: (context, state) {
          final q = state.uri.queryParameters;
          return MaterialPage(
            fullscreenDialog: true,
            child: MvPlayerPage(
              id: q['id'] ?? '',
              hash: q['hash'] ?? '',
              name: q['name'] ?? '',
              artist: q['artist'] ?? '',
              coverUrl: q['cover'] ?? '',
              mixSongId: q['mixSongId'] ?? '',
            ),
          );
        },
      ),
      GoRoute(
        path: '/netease-login',
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          // `?relogin=1`：设置页「切换账号」进来，直接出新码顶替旧账号；
          // 否则已登录只回显账号、未登录才拉码。
          child: NeteaseLoginPage(
            forceRelogin: state.uri.queryParameters['relogin'] == '1',
          ),
        ),
      ),
      GoRoute(
        path: '/bili-login',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          fullscreenDialog: true,
          child: BiliLoginPage(
            forceRelogin: state.uri.queryParameters['relogin'] == '1',
          ),
        ),
      ),
      // 歌曲详情：**顶级路由**（与 /player、/login 同层）。
      //
      // 必须放这儿，不能塞进下面的 StatefulShellBranch —— 否则从顶级路由
      // （播放页 `/player`、玩家页 `/player/lyrics`）push 它时，go_router 生成的
      // match list 里会同时出现「shell 的 page」与「imperative 携带的 shell page」，
      // 二者共用同一个 `ShellRouteMatch.pageKey`（`ValueKey(route.hashCode)`，见
      // go_router `src/match.dart`），于是 NavigatorState 的
      // _debugCheckDuplicatedPageKeys 断言失败：
      //   '!keyReservation.contains(key)': is not true.
      // 也不能用 `parentNavigatorKey: overtoneNavigatorKey` 绕 —— go_router 在
      // `route.dart:481` 明确断言「branch 内子路由的 parentNavigatorKey 必须为 null
      // 或等于该 branch 自己的 navigatorKey」，那样会在**构造路由表时**直接崩。
      // 想让它渲染在根 navigator，唯一正确做法就是定义在顶级。
      GoRoute(
        path: '/song',
        pageBuilder: (context, state) {
          final q = state.uri.queryParameters;
          return MaterialPage(
            child: SongDetailPage(
              id: q['id'] ?? '',
              // 玩家页传的是 `platform`；兼容深链惯用的 `src`。
              platform: MusicPlatform.fromWire(q['platform'] ?? q['src'] ?? ''),
              name: q['name'] ?? '',
              artist: q['artist'] ?? '',
              // 缺了歌手 id，「歌手」按钮会永远禁用（artistTapFor 返回 null）。
              artistId: q['artistId'] ?? '',
              album: q['album'] ?? '',
              coverUrl: q['cover'] ?? '',
              hash: q['hash'] ?? '',
              mixSongId: q['mixSongId'] ?? '',
              durationMs: int.tryParse(q['duration'] ?? '') ?? 0,
            ),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return RootShell(location: state.uri.path, child: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => const ExplorePage(),
              ),
              GoRoute(
                path: '/daily',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: DailyRecommendPage()),
              ),
              GoRoute(
                path: '/discovery',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: DiscoveryPage()),
              ),
              GoRoute(
                path: '/ranks',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: RankListPage()),
              ),
              // Desktop-first Personal FM shell. Android discover/profile
              // entries still start the session and open the player instead.
              GoRoute(
                path: '/fm',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: FmPage()),
              ),
              GoRoute(
                path: '/rank/:id',
                pageBuilder: (context, state) {
                  final extra = state.extra is PlaylistBrief
                      ? state.extra as PlaylistBrief
                      : null;
                  return MaterialPage(
                    child: PlaylistDetailPage(
                      id: state.pathParameters['id'] ?? '',
                      isRank: true,
                      // src 缺省时退回 extra 带来的平台——调用方忘带
                      // `?src=` 时不至于把网易榜按酷狗口径加载。
                      platform: MusicPlatform.fromWire(
                        state.uri.queryParameters['src'] ??
                            extra?.platform.wireName ??
                            '',
                      ),
                      initialBrief: extra,
                    ),
                  );
                },
              ),
              GoRoute(
                path: '/playlist/:id',
                pageBuilder: (context, state) {
                  final isRankQuery =
                      state.uri.queryParameters['type'] == 'rank' ||
                      state.uri.queryParameters['isRank'] == 'true';
                  final initialBrief = state.extra is PlaylistBrief
                      ? state.extra as PlaylistBrief
                      : null;
                  final isRank = isRankQuery || (initialBrief?.isRank ?? false);
                  return MaterialPage(
                    child: PlaylistDetailPage(
                      id: state.pathParameters['id'] ?? '',
                      initialBrief: initialBrief,
                      isRank: isRank,
                      platform: MusicPlatform.fromWire(
                        state.uri.queryParameters['src'] ??
                            initialBrief?.platform.wireName ??
                            '',
                      ),
                    ),
                  );
                },
              ),
              GoRoute(
                path: '/album/:id',
                pageBuilder: (context, state) => MaterialPage(
                  child: AlbumDetailPage(
                    id: state.pathParameters['id'] ?? '',
                    platform: MusicPlatform.fromWire(
                      state.uri.queryParameters['src'] ?? '',
                    ),
                  ),
                ),
              ),
              GoRoute(
                path: '/artist/:id',
                pageBuilder: (context, state) => MaterialPage(
                  child: ArtistDetailPage(
                    id: state.pathParameters['id'] ?? '',
                    platform: MusicPlatform.fromWire(
                      state.uri.queryParameters['src'] ?? '',
                    ),
                  ),
                ),
              ),
              GoRoute(
                path: '/recommend',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: RecommendHubPage()),
              ),
              GoRoute(
                path: '/search',
                pageBuilder: (context, state) =>
                    MaterialPage(child: const SearchPage()),
              ),
              // 注：`/song` 已上提到**顶级路由**（见本文件 routes 开头），
              // 不能留在 branch 里 —— 原因见那里的注释。
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfilePage(),
              ),
              // EchoMusic 风格「个人中心」独立内容页（身份/等级/档案/会员）。
              GoRoute(
                path: '/profile/detail',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: ProfileDetailPage()),
              ),
              GoRoute(
                path: '/history',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: HistoryPage()),
              ),
              GoRoute(
                path: '/likes',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: LikesPage()),
              ),
              GoRoute(
                path: '/cloud',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: CloudPage()),
              ),
              GoRoute(
                path: '/settings',
                pageBuilder: (context, state) =>
                    const MaterialPage(child: SettingsPage()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class OvertoneApp extends ConsumerWidget {
  const OvertoneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(_routerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final mode = settings.materialThemeMode;

    // 主题色 / 深浅色在运行中换了之后，系统媒体通知的着色也得跟过去
    // （audio_service 只在启动时收一次色彩，这里补发一份新配置）。
    ref.listen<AppSettings>(settingsControllerProvider, (previous, next) {
      if (previous == null) return;
      if (previous.accent == next.accent &&
          previous.materialThemeMode == next.materialThemeMode) {
        return;
      }
      final brightness = switch (next.materialThemeMode) {
        ThemeMode.dark => Brightness.dark,
        ThemeMode.light => Brightness.light,
        ThemeMode.system =>
          WidgetsBinding.instance.platformDispatcher.platformBrightness,
      };
      unawaited(pushMediaNotificationAccent(brightness, next.accent));
      // 系统导航栏/状态栏图标色也只在启动时设过一次，切浅/深色后要重设，
      // 否则底部手势条区域会留着上一次的底色。
      applyOvertoneSystemUi(
        brightness,
        background: overtonePaletteFor(brightness, accent: next.accent).bg,
      );
    });

    // 数据层/托盘等没有 BuildContext 的地方读全局实例，这里跟设置对齐。
    applyAppLanguage(settings.language);

    return MaterialApp.router(
      title: l10n.fanYin,
      // 显式传解析后的 Locale：数据层读的全局实例与 MaterialApp 必须同源。
      locale: resolveAppLocale(settings.language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: buildOvertoneTheme(Brightness.light, accent: settings.accent),
      darkTheme: buildOvertoneTheme(Brightness.dark, accent: settings.accent),
      scrollBehavior: isDesktopPlatform
          ? const _NoScrollbarScrollBehavior()
          : null,
      routerConfig: router,
      scaffoldMessengerKey: overtoneScaffoldMessengerKey,
      // Android 13+ 预测性返回的“框架能否处理返回”旗标只能从这里上报：
      // 引擎见到 false 就直接结束 Activity，返回事件根本到不了 go_router。
      //
      // 默认处理器（WidgetsApp._defaultOnNavigationNotification）只看**出事儿的
      // 那个 Navigator** 的 canPop。从顶级路由（/player、/song、/login…）返回到
      // shell 分支二级页时：根 Navigator 只剩 shell 一个页面、canPop=false，
      // 于是上报 false；而真正还能 pop 的分支 Navigator 历史没变、压根不发通知，
      // 它的能力从未被上报——紧接着下一次侧滑返回就退应用。
      // （flutter/flutter#153672：StatefulShellRoute + 顶级路由的已知回归，
      // Flutter 3.24 起；框架侧 PR #186705 只修了 PopScope 变体，修不了这个形态。）
      //
      // 用 go_router 自己的 canPop 兜底：它会递归进 StatefulShellBranch 判断
      // （delegate.dart `GoRouterDelegate.canPop`），分支还能 pop 就上报 true，
      // 返回事件于是能进 `GoRouterDelegate.popRoute`，由 `_findCurrentNavigator`
      // 找到分支 Navigator 弹掉栈顶。notification.canHandlePop 保留默认语义，
      // 继续覆盖 PopScope(canPop:false) 之类的路由级拦截。
      onNavigationNotification: (notification) {
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle == null || lifecycle == AppLifecycleState.detached) {
          // 与默认处理器一致：应用未就绪时不碰引擎旗标。
          return true;
        }
        SystemNavigator.setFrameworkHandlesBack(
          notification.canHandlePop || router.canPop(),
        );
        return true;
      },
      builder: (context, child) {
        // 状态栏 / 导航栏由 ArchiveSkinScope 按**生效中**的主题设置（皮肤会再盖
        // 一层 Theme，这里只看到基准主题）。
        final content = child ?? const SizedBox.shrink();
        // MV 浮动小窗叠在所有路由之上（引擎未活时自身零尺寸、不挡交互）。
        final stack = Stack(
          children: [
            Positioned.fill(child: content),
            const Positioned.fill(child: MvMiniWindow()),
          ],
        );
        // 全局播放提示挂在根上：`/player` 在 shell 之外，页面内提示既覆盖
        // 不到所有入口，桌面播放页也根本没有错误位。
        //
        // 皮肤作用域也放根上：所有路由共用同一张调色板，避免逐页包一层。
        final app = ArchiveSkinScope(
          child: SessionExpiryGate(
            router: router,
            child: PlayerErrorPrompt(router: router, child: stack),
          ),
        );
        // 界面缩放（设置 → 外观，默认 100%）。车机这类「逻辑像素 = 物理像素」
        // 的大屏上，1920 逻辑宽的布局元素显得松散，按 125% 折算成 1536 逻辑宽
        // 再放大，等效提高 dpr，页面里的响应式断点无需改动。
        //
        // 缩放比例是**用户设置**而不是按屏幕宽度推算：桌面 1920@100% 和车机
        // 1920 逻辑宽完全一样，按宽度猜会把普通桌面一起放大。车机构建用
        // `--dart-define=OVERTONE_UI_SCALE_PERCENT=125` 预置默认值。
        final uiScale = ref.watch(
          settingsControllerProvider.select((s) => s.uiScalePercent),
        );
        final scaled = _DesignScale(percent: uiScale, child: app);

        if (isDesktopPlatform) {
          // 桌面端**必须**挡住 Flutter 语义树进 Windows 无障碍桥：
          // 打开后高频 hover/列表/动画会把 ui::AXTree 更新打崩
          // （accessibility_bridge.cc “will not be in the tree and is not the
          // new root”），随后 Lost connection / 闪退。这不是可读性取舍，
          // 是 Win32 embedder 的稳定边界——要屏幕阅读器得先修桥再放开。
          return ExcludeSemantics(child: scaled);
        }
        return scaled;
      },
    );
  }
}

/// 按用户设置的百分比放大整个界面：内容按 `100 / percent` 的逻辑尺寸布局，
/// 再等比放大铺满屏幕。[percent] <= 100 时原样返回（与未引入缩放前一致）。
class _DesignScale extends StatelessWidget {
  const _DesignScale({required this.percent, required this.child});

  final int percent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (percent <= 100) return child;
    final scale = percent / 100;
    final logical = mq.size / scale;
    return MediaQuery(
      data: mq.copyWith(
        size: logical,
        devicePixelRatio: mq.devicePixelRatio * scale,
        padding: mq.padding / scale,
        viewPadding: mq.viewPadding / scale,
        viewInsets: mq.viewInsets / scale,
      ),
      // 必须用 FittedBox 而不是 Transform.scale：RenderTransform 的命中检测
      // 仍按缩放前的 child 尺寸（逻辑 1280x720）判断，物理坐标落在下半屏
      // （y > 720）时就整个点不到了。FittedBox 会把指针坐标正确逆变换回
      // child 坐标系，并保证自身铺满父约束。
      // MaterialApp.builder 给的是 loose 约束（0..宽 / 0..高），FittedBox 会
      // 按 constrain(child.size) 把自己定成 1280x720 停在左上角、右下留黑。
      // 先用 SizedBox.expand 给它 tight 约束，FittedBox 才会铺满整屏。
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: logical.width,
            height: logical.height,
            child: child,
          ),
        ),
      ),
    );
  }
}
