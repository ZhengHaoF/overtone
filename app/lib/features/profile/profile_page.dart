import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/track.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/features.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/registry.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/hero_tags.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../core/theme/responsive.dart';
import '../../data/storage/queue_store.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/likes/likes_controller.dart';
import '../../features/profile/source_account.dart';
import '../../features/profile/source_library_controller.dart';
import '../../features/rank/rank_hero.dart' show rankHeroFlightShuttle;
import '../../features/settings/settings_controller.dart';
import '../../shared/widgets/archive_chrome.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/cover_box.dart';
import '../../shared/widgets/smooth_scroll.dart';
import 'package:overtone/l10n/l10n.dart';

/// 「我的」— 乐库入口页。
///
/// 只放：紧凑用户入口（→ `/profile/detail` 个人中心）、乐库统计、歌单、设置快捷。
/// 账号身份 / 等级 / 关注粉丝 / 档案 / 会员**不在此页**，见 [ProfileDetailPage]。
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  /// Distinct tracks in local play history. `null` until the DB answers, so the
  /// tile can render a placeholder instead of a wrong `0`.
  int? _historyCount;
  int _selectedPlaylistTab = 0;
  final GlobalKey _playlistsSectionKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authControllerProvider.notifier).refreshProfile();
      _loadHistoryCount();
      // 资料库按当前账号源拉一次（[SourceLibraryNotifier] 也会兜底自拉）。
      final platform = ref.read(effectiveAccountSourceProvider);
      ref.read(sourceLibraryProvider(platform).notifier).loadPlaylists();
    });
  }

  Future<void> _loadHistoryCount() async {
    try {
      final store = await QueueStore.open();
      final count = await store.historyCount();
      if (!mounted) return;
      setState(() => _historyCount = count);
    } catch (_) {
      // Leave null → renders as placeholder rather than a misleading 0.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    final isDesktop = isDesktopView(context);
    final listBottomSpacer = isDesktop ? 48.0 : 140.0;
    ref.watch(settingsControllerProvider.select((s) => s.themeMode));
    final settings = ref.watch(settingsControllerProvider);
    final likesCount = ref.watch(likesProvider).length;

    // 账号源：页面级切换（见 source_account.dart），默认取设置里的默认源。
    final accountSources = ref.watch(accountSourcePlatformsProvider);
    final accountPlatform = ref.watch(effectiveAccountSourceProvider);
    final account = ref.watch(sourceAccountProvider(accountPlatform));
    final isKugou = accountPlatform == MusicPlatform.kugou;
    final library = ref.watch(sourceLibraryProvider(accountPlatform));
    // 云端歌单读能力（合集/收藏夹口径，B4 落地前 B 站没有）。没有它
    // 就不出「去登录」引导——登录了也没有可同步的歌单，是假入口
    // （多音源方案 §3.2）。B4 落地后 B 站自动获得引导，无需特判。
    // 注：登录路由本身的有效性由 [canLoginSource] 在个人中心页把关；
    // B3（账号）排期早于 B4（内容面），有读能力时必有登录入口。
    final canReadPlaylists =
        musicSourceRegistry?.capability<UserPlaylistReadSource>(
          accountPlatform,
        ) !=
        null;

    final realLikesCount = account.isLogged
        ? (library.likedPlaylist?.trackCount ??
              (library.likedTracks.isNotEmpty
                  ? library.likedTracks.length
                  : likesCount))
        : likesCount;

    final displayName = account.isLogged
        ? (account.nickname.isEmpty ? l10n.yongHu : account.nickname)
        : (account.restored ? l10n.youKe : '…');
    final displaySub = account.isLogged
        ? (account.isVip
              ? (isKugou ? l10n.gaiNianHuiYuan : context.l10n.heiJiaoHuiYuan)
              : context.l10n.yiDengLuChaKanGeRenZhongXin)
        : context.l10n.weiDengLuGongKaiNeiRongKeYong;
    final avatarUrl = account.avatarUrl;

    final playlistStatValue = !account.isLogged
        ? '—'
        : (library.loading && !library.loaded
              ? '—'
              : '${library.totalPlaylistsCount}');
    // 歌单在第一个页签里：先切页签，切完这一帧再滚到卡片。
    void revealTabSection(GlobalKey key) {
      final ctx = key.currentContext;
      if (ctx == null) return;
      // 页签栏是吸顶的，会盖住内容顶部这几十像素，alignment 让出一截。
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.08,
      );
    }

    void revealPlaylists() => revealTabSection(_playlistsSectionKey);

    void onPlaylistStatTap() {
      if (!account.isLogged) {
        // 没有云端歌单的源（B 站 B4 落地前）不跳转，
        // 去了也是死路由。
        if (canReadPlaylists) {
          context.push(loginRouteFor(accountPlatform));
        }
        return;
      }
      revealPlaylists();
    }

    // 没有云端歌单的源（B 站，合集/收藏夹属 B4）不出「需登录」——
    // 登录了也没有可同步的歌单，摆个去登录的入口就是假入口。
    final playlistStatHint = !account.isLogged
        ? (canReadPlaylists ? l10n.xuDengLu : context.l10n.zanBuZhiChi)
        : null;

    return ArchivePageScaffold(
      // 页头对齐「探索发现」：顶部居中页面标题。
      // 右上角齿轮是「设置」的唯一入口（原「歌单 / 设置」页签已移除，
      // 设置内容也不再在这里复制一份，统一进 /settings）。
      appBar: AppBar(
        title: Text(context.l10n.woDe),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: context.l10n.sheZhi,
            onPressed: () => context.push('/settings'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      // 单层滚动：身份卡、统计卡、入口卡组与歌单全排在同一条
      // CustomScrollView 里，任何一段都不再有自己的滚动视口。
      body: SmoothCustomScrollView(
        slivers: [
          // 账号源切换条：多源启用才出（账号身份按源区分，不混排）。
          // 顶部间距由 SourceFilterBar 自带，与其它页面对齐。
          if (accountSources.length > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvertoneSpacing.lg,
                ),
                child: SourceFilterBar(
                  platforms: accountSources,
                  selected: accountPlatform,
                  showAll: false,
                  horizontalPadding: 0,
                  onSelect: (p) {
                    // 切源同时改写全局默认源（「全部」不写），下个入口跟着走同一源。
                    ref
                        .read(settingsControllerProvider.notifier)
                        .syncDefaultSourceFromFilter(p);
                    if (p != null) {
                      ref.read(accountSourceProvider.notifier).state = p;
                    }
                  },
                ),
              ),
            ),
          // 身份横幅常驻：账号身份与乐库统计始终在页首。
          // 方案2「主色横幅」：默认皮肤合成一张主色渐变横幅（16%→4%，
          // 对齐入口卡整卡低强度渐变语言），整页唯一焦点色块；
          // archive 皮肤保持硬边平涂卡片。
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OvertoneSpacing.lg,
                OvertoneSpacing.sm,
                OvertoneSpacing.lg,
                OvertoneSpacing.md,
              ),
              child: _IdentityCard(
                archive: archive,
                child: Column(
                  children: [
                    // 紧凑用户入口 → 独立「个人中心」页（对齐 Echo 的 Profile 内容页）。
                    InkWell(
                      borderRadius: BorderRadius.circular(OvertoneRadius.tile),
                      onTap: () => context.push('/profile/detail'),
                      child: Row(
                        children: [
                          Container(
                            decoration: archive
                                ? BoxDecoration(
                                    border: Border.all(
                                      color: theme.textTertiary,
                                    ),
                                  )
                                : null,
                            child: CoverBox(
                              seed: avatarUrl.isNotEmpty
                                  ? avatarUrl
                                  : 'avatar-guest',
                              size: 56,
                              radius: archive ? 0 : 999,
                              child: avatarUrl.isNotEmpty
                                  ? null
                                  : Icon(
                                      Icons.person_rounded,
                                      color: OvertoneTheme.of(
                                        context,
                                      ).onCoverMuted,
                                      size: 32,
                                    ),
                            ),
                          ),
                          const SizedBox(width: OvertoneSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName, style: theme.title),
                                const SizedBox(height: 4),
                                Text(displaySub, style: theme.caption),
                              ],
                            ),
                          ),
                          if (archive)
                            Icon(
                              Icons.chevron_right_rounded,
                              color: theme.textSecondary,
                            )
                          else
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  context.l10n.geRenZhongXin,
                                  style: theme.caption.copyWith(
                                    color: theme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: theme.primary,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    // 统计行留在身份卡内（原结构与原样式）。
                    const SizedBox(height: OvertoneSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            label: context.l10n.woXiHuan,
                            value: '$realLikesCount',
                            valueColor: archive ? null : theme.primary,
                            onTap: () => context.push('/likes'),
                          ),
                        ),
                        _Divider(
                          color: archive
                              ? null
                              : theme.primary.withValues(alpha: 0.18),
                        ),
                        Expanded(
                          child: _Stat(
                            label: context.l10n.zuiJinBoFang,
                            value: _historyCount == null
                                ? '—'
                                : '$_historyCount',
                            valueColor: archive ? null : theme.primary,
                            onTap: () => context.push('/history'),
                          ),
                        ),
                        _Divider(
                          color: archive
                              ? null
                              : theme.primary.withValues(alpha: 0.18),
                        ),
                        Expanded(
                          child: _Stat(
                            label: context.l10n.geDan,
                            value: playlistStatValue,
                            hint: playlistStatHint,
                            valueColor: archive ? null : theme.primary,
                            onTap: onPlaylistStatTap,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 歌单直接接在同一套滚动里（原「歌单 / 设置」页签已移除：
          // 设置统一走右上角齿轮 → /settings，不再在本页复制一份快捷项）。
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OvertoneSpacing.lg,
                OvertoneSpacing.md,
                OvertoneSpacing.lg,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 入口已上移到统计卡下方的圆角卡组（只收真实入口）：
                  // 「本地音乐 / 下载管理」这类无真实能力的占位入口不再复活。
                  // 云盘是账号资产：当前账号源具备该能力才显示（酷狗/网易都有）；
                  // 再 AND 功能子开关（设置里关掉「音乐云盘」即隐藏）。
                  if (musicSourceRegistry?.capability<CloudDiskSource>(
                            accountPlatform,
                          ) !=
                          null &&
                      settings.isFeatureEnabled(
                        accountPlatform,
                        SourceFeature.cloud,
                      )) ...[
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: _LinkTile(
                        icon: Icons.cloud_rounded,
                        title: context.l10n.yinYueYunPan,
                        subtitle: account.isLogged
                            ? context.l10n.yunDuanSiYouWenJianKu
                            : context.l10n.dengLuHouChaKanYunPan,
                        onTap: () => context.push('/cloud'),
                      ),
                    ),
                    const SizedBox(height: OvertoneSpacing.md),
                  ],
                  Column(
                    key: _playlistsSectionKey,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 节标题移出卡片（方案2）：「我的歌单」+ 刷新在卡外，
                      // 歌单行进标准卡，与入口卡组同语言。
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          4,
                          0,
                          0,
                          OvertoneSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Text(
                              context.l10n.woDeGeDan,
                              style: theme.section.copyWith(fontSize: 16),
                            ),
                            const Spacer(),
                            if (account.isLogged)
                              IconButton(
                                icon: library.loading
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.refresh_rounded,
                                        size: 20,
                                      ),
                                tooltip: context.l10n.shuaXinGeDan,
                                onPressed: library.loading
                                    ? null
                                    : () => ref
                                          .read(
                                            sourceLibraryProvider(
                                              accountPlatform,
                                            ).notifier,
                                          )
                                          .loadPlaylists(force: true),
                              ),
                          ],
                        ),
                      ),
                      if (!account.isLogged) ...[
                        GlassSurface(
                          padding: const EdgeInsets.all(OvertoneSpacing.lg),
                          child: _playlistPlaceholder(
                            theme: theme,
                            message: canReadPlaylists
                                ? context.l10n
                                      .dengLuZhangHaoHouJiKeTongBuZiJianYuShouCangG(
                                        accountPlatform.label,
                                      )
                                : context.l10n.zanWuYunDuanGeDan(
                                    accountPlatform.label,
                                  ),
                            loginRoute: canReadPlaylists
                                ? loginRouteFor(accountPlatform)
                                : null,
                          ),
                        ),
                      ] else ...[
                        Center(
                          child: SegmentedButton<int>(
                            segments: [
                              ButtonSegment<int>(
                                value: 0,
                                label: Text(
                                  context.l10n.ziJian(
                                    library.createdPlaylists.length,
                                  ),
                                ),
                              ),
                              ButtonSegment<int>(
                                value: 1,
                                label: Text(
                                  context.l10n.shouCang_2(
                                    library.collectedPlaylists.length,
                                  ),
                                ),
                              ),
                            ],
                            selected: {_selectedPlaylistTab},
                            onSelectionChanged: (set) => setState(
                              () => _selectedPlaylistTab = set.first,
                            ),
                          ),
                        ),
                        const SizedBox(height: OvertoneSpacing.md),
                        GlassSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvertoneSpacing.lg,
                            vertical: OvertoneSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _buildPlaylistList(
                              _selectedPlaylistTab == 0
                                  ? library.createdPlaylists
                                  : library.collectedPlaylists,
                              isCreatedTab: _selectedPlaylistTab == 0,
                              isLoading: library.loading && !library.loaded,
                              error: library.error,
                              theme: theme,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          // 底部留白全页只算一次：内容 sliver 自己不再带底距，
          // 避免与这层叠加成双份、或被悬浮 Dock 压住。
          SliverToBoxAdapter(child: SizedBox(height: listBottomSpacer)),
        ],
      ),
    );
  }

  /// 「我的歌单」未登录占位卡：有登录入口时引导去登录；没有时
  /// （B 站 B3/B4 落地前）只说明该源没有云端歌单——**不摆去登录的
  /// 假入口**（多音源方案 §3.2 口径）。
  Widget _playlistPlaceholder({
    required OvertoneTheme theme,
    required String message,
    required String? loginRoute,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: OvertoneSpacing.md,
        vertical: OvertoneSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: theme.surfaceElevated.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(OvertoneRadius.tile),
      ),
      child: Column(
        children: [
          Icon(
            Icons.queue_music_rounded,
            size: 32,
            color: theme.textSecondary.withValues(alpha: 0.7),
          ),
          const SizedBox(height: OvertoneSpacing.sm),
          Text(message, style: theme.caption, textAlign: TextAlign.center),
          if (loginRoute != null) ...[
            const SizedBox(height: OvertoneSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
              ),
              onPressed: () => context.push(loginRoute),
              child: Text(context.l10n.liJiDengLu),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildPlaylistList(
    List<PlaylistBrief> playlists, {
    required bool isCreatedTab,
    required bool isLoading,
    required String error,
    required OvertoneTheme theme,
  }) {
    if (isLoading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: OvertoneSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (playlists.isEmpty) {
      final emptyHint = error.isNotEmpty
          ? error
          : (isCreatedTab
                ? context.l10n.zanWuZiJianGeDan
                : context.l10n.zanWuShouCangGeDan);
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: OvertoneSpacing.xl),
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.music_note_rounded,
                  size: 32,
                  color: theme.textSecondary.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 8),
                Text(emptyHint, style: theme.caption),
              ],
            ),
          ),
        ),
      ];
    }

    final rows = playlists.map((p) {
      final sub = context.l10n.shou_6(
        p.trackCount,
        p.creator.isNotEmpty ? ' · ${p.creator}' : '',
      );
      // 非酷狗歌单详情必须带 src，否则会落到酷狗口径的详情页取空数据。
      final src = p.platform == MusicPlatform.kugou
          ? ''
          : '?src=${p.platform.wireName}';
      return InkWell(
        borderRadius: BorderRadius.circular(OvertoneRadius.tile),
        onTap: () => context.push('/playlist/${p.id}$src', extra: p),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              _PlaylistTileCover(playlist: p, size: 48),
              const SizedBox(width: OvertoneSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: theme.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sub,
                      style: theme.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: theme.textSecondary),
            ],
          ),
        ),
      );
    }).toList();

    // 行间发丝分隔（方案2：歌单进标准卡，对齐 TrackTile 行语言）；
    // 分隔线从封面文字起始处缩进，与行首封面左对齐。
    return [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0)
          Divider(height: 1, thickness: 1, indent: 64, color: theme.divider),
        rows[i],
      ],
    ];
  }

  // 原「设置」页签里的快捷项（更多设置 / 定时停止 / 音质 / 主题外观 / 关于）
  // 已整体移除：这些都只在 /settings 里维护一份，避免两处入口同一份设置。
}

/// 方案2「主色横幅」：默认皮肤把身份+统计合成一张主色渐变横幅
/// （16%→4%，对齐第 4 期「入口卡整卡低强度渐变」语言），整页唯一焦点
/// 色块；archive 皮肤保持硬边平涂卡片。
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.archive, required this.child});

  final bool archive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (archive) {
      return GlassSurface(
        padding: const EdgeInsets.all(OvertoneSpacing.lg),
        child: child,
      );
    }
    final theme = OvertoneTheme.of(context);
    // Material + Ink：让横幅内的点击涟漪有面可落（同 GlassSurface 的做法）。
    return Material(
      color: Colors.transparent,
      elevation: theme.palette.isLight ? 1 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvertoneRadius.floating),
        side: BorderSide(color: theme.primary.withValues(alpha: 0.14)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.primary.withValues(alpha: 0.16),
              theme.primary.withValues(alpha: 0.04),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(OvertoneSpacing.lg),
          child: child,
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.hint,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;

  /// Optional secondary line under the value (e.g. why a value is missing).
  final String? hint;

  /// 方案2：主色横幅内统计数字用 primary（archive 皮肤不传，保持原色）。
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    // Fixed height so a placeholder (`—`) and a real number don't shift the
    // row when the async values land. Sized for label + value + hint.
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvertoneRadius.tile),
      child: SizedBox(
        // 有 hint 时再撑高给「需登录」副标题留位，三个统计格高度保持一致。
        height: hint != null ? 76 : 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(label, style: theme.caption),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.section.copyWith(fontSize: 22, color: valueColor),
            ),
            if (hint != null) ...[
              const SizedBox(height: 3),
              Text(
                hint!,
                style: theme.caption.copyWith(fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider({this.color});

  /// 方案2：主色横幅内分隔线用主色低透明度，避免黑灰线压住色块。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      color: color ?? OvertoneTheme.of(context).divider,
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;

  /// Shown as a secondary line, and as the trailing value when short enough
  /// to read as a status (e.g. 「15 分钟」/「HQ」/「深色」).
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Prefer Material onSurface so titles stay readable even if static
    // Overtone tokens are briefly stale during a theme switch.
    final scheme = Theme.of(context).colorScheme;
    final theme = OvertoneTheme.of(context);
    final body = theme.body.copyWith(color: scheme.onSurface);
    final sub = subtitle;
    return ListTile(
      leading: Icon(icon, color: scheme.onSurfaceVariant),
      title: Text(title, style: body),
      subtitle: sub == null || sub.isEmpty
          ? null
          : Text(sub, style: theme.caption),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: scheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class _PlaylistTileCover extends ConsumerWidget {
  const _PlaylistTileCover({required this.playlist, this.size = 48});

  final PlaylistBrief playlist;
  final double size;

  static bool _isNetwork(String? url) {
    if (url == null) return false;
    final s = url.trim();
    return (s.startsWith('http://') || s.startsWith('https://')) &&
        !s.contains('mock://');
  }

  /// Matches [PlaylistDetailPage]'s non-rank header Hero so the tile flies.
  Widget _withHero(Widget cover) {
    final id = playlist.id;
    if (id.isEmpty) return cover;
    return Hero(
      tag: OvertoneHeroTags.playlistCover(id),
      flightShuttleBuilder: rankHeroFlightShuttle,
      child: cover,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = playlist;
    final theme = OvertoneTheme.of(context);
    final library = ref.watch(sourceLibraryProvider(p.platform));

    final isLiked =
        p.isDefault &&
        (p.name == '我喜欢' ||
            p.name.contains('喜欢') ||
            p.name.toLowerCase().contains('like'));
    final isDefaultCollect =
        p.isDefault && (p.name == '默认收藏' || p.name.contains('收藏'));

    // Check if we have a direct valid cover URL
    String targetCover = _isNetwork(p.coverUrl) ? p.coverUrl : '';

    // If it's "我喜欢" and direct cover is empty, check if first song in likedTracks has cover
    if (isLiked && targetCover.isEmpty) {
      final firstSongCover = library.likedTracks
          .where((t) => _isNetwork(t.coverUrl))
          .firstOrNull
          ?.coverUrl;
      if (firstSongCover != null && firstSongCover.isNotEmpty) {
        targetCover = firstSongCover;
      }
    }

    // 1. If we have a valid network cover, show CoverBox with real image!
    if (targetCover.isNotEmpty) {
      final coverWidget = _withHero(
        CoverBox(
          seed: targetCover,
          size: size,
          radius: OvertoneRadius.cover,
          child: isLiked
              ? Icon(
                  Icons.favorite_rounded,
                  color: OvertoneTheme.of(context).onCoverMuted,
                  size: 24,
                )
              : (isDefaultCollect
                    ? Icon(
                        Icons.bookmark_rounded,
                        color: OvertoneTheme.of(context).onCoverMuted,
                        size: 24,
                      )
                    : Icon(
                        Icons.queue_music_rounded,
                        color: OvertoneTheme.of(context).onCoverMuted,
                        size: 24,
                      )),
        ),
      );

      // If it's "我喜欢", add a subtle corner heart badge on top of the first song's cover
      if (isLiked) {
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              coverWidget,
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: theme.favorite,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return coverWidget;
    }

    // 2. No network cover available: render brand-solid iconic cover.
    if (isLiked) {
      return _withHero(
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OvertoneRadius.card),
            color: theme.favorite,
          ),
          child: const Center(
            child: Icon(Icons.favorite_rounded, color: Colors.white, size: 24),
          ),
        ),
      );
    }

    if (isDefaultCollect) {
      return _withHero(
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OvertoneRadius.card),
            color: theme.primary,
          ),
          child: const Center(
            child: Icon(Icons.bookmark_rounded, color: Colors.white, size: 24),
          ),
        ),
      );
    }

    // 3. Generic playlist fallback
    return _withHero(
      CoverBox(
        seed: p.id,
        size: size,
        radius: OvertoneRadius.cover,
        child: Icon(
          Icons.queue_music_rounded,
          color: OvertoneTheme.of(context).onCoverMuted,
          size: 24,
        ),
      ),
    );
  }
}
