import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/search_result.dart';
import '../../core/models/track.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/registry.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../features/player/player_controller.dart';
import '../../features/profile/source_account.dart';
import '../../features/profile/source_library_controller.dart';
import '../../features/settings/settings_controller.dart';
import '../../core/theme/hero_tags.dart';
import '../../shared/widgets/archive_chrome.dart';
import '../../shared/widgets/async_body.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/cover_box.dart' show CoverHero;
import '../../shared/widgets/removable_row.dart';
import 'likes_controller.dart';
import '../../shared/widgets/smooth_scroll.dart';
import 'package:overtone/l10n/l10n.dart';

/// 「我喜欢」里取不到详情的曲目：**灰行 + 原因**，不可点播。
///
/// 以前这类条目被静默丢弃（网易实测：歌单 1009 条 / 详情只回 983 条，
/// 差的 26 条是下架或无版权），列表数量对不上、用户也不知道为什么少歌。
class _UnavailableLikedTile extends StatelessWidget {
  const _UnavailableLikedTile({required this.item});

  final UnavailableLikedTrack item;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return Opacity(
      opacity: 0.55,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvertoneSpacing.lg,
          vertical: 10,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.surfaceElevated,
                borderRadius: BorderRadius.circular(OvertoneRadius.tag),
              ),
              child: Icon(
                Icons.music_off_rounded,
                size: 20,
                color: theme.textTertiary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${item.id}',
                    style: theme.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.reason,
                    style: theme.caption.copyWith(color: theme.textTertiary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum LikesSortType {
  added,
  name,
  artist;

  String get label => switch (this) {
        added => l10n.moRenPaiXu,
        name => l10n.geQuMing,
        artist => l10n.geShouMing,
      };
}

/// 排序选择：底部 sheet，标题行「N 首 · 排序」和 AppBar 图标共用。
Future<void> showLikesSortPicker(
  BuildContext context,
  LikesSortType current,
  ValueChanged<LikesSortType> onSelected,
) async {
  final theme = OvertoneTheme.of(context);
  final selected = await showOvertoneBottomSheet<LikesSortType>(
    context: context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        for (final type in LikesSortType.values)
          ListTile(
            title: Text(type.label, style: theme.body),
            trailing: type == current
                ? Icon(Icons.check_rounded, color: theme.primary)
                : null,
            onTap: () => Navigator.pop(sheetContext, type),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
  if (selected != null) onSelected(selected);
}

class LikesPage extends ConsumerStatefulWidget {
  const LikesPage({super.key});

  @override
  ConsumerState<LikesPage> createState() => _LikesPageState();
}

class _LikesPageState extends ConsumerState<LikesPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late final TabController _tabController;
  bool _isSearching = false;
  String _searchQuery = '';
  LikesSortType _sortType = LikesSortType.added;

  /// 歌曲 Tab 内的音源筛选：`null` = 全部源。初始值取设置里的「默认源」
  /// （只有一个源时不筛选，见方案 §11「切换音源」轻量机制）。
  MusicPlatform? _sourceFilter;

  /// 上一次渲染时用的 Tab 索引。
  int _tabIndex = 0;

  /// 「歌手 / 专辑」两个 Tab 只反映**酷狗账号**的云收藏（关注歌手 / 收藏
  /// 专辑），网易侧没有对应口径。酷狗整源被关掉时这两个 Tab 直接隐藏。
  late bool _kugouCollectionsTab;

  void _syncTabController(bool kugouEnabled) {
    if (kugouEnabled == _kugouCollectionsTab) return;
    final old = _tabController;
    _kugouCollectionsTab = kugouEnabled;
    _tabIndex = 0;
    _tabController = TabController(length: kugouEnabled ? 3 : 1, vsync: this);
    _tabController.addListener(_onTabChanged);
    // 旧 controller 还被本帧的 TabBar/TabBarView 引用，等帧末再销毁，
    // 避免 removeListener 撞上已 dispose 的对象。
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// 只在索引**真的变了**时重建。
  ///
  /// 原来这里无条件 setState：TabBarView 拖动期间 offset 每帧都在变，
  /// 三个 Tab 的列表（歌单/歌手/专辑）会被逐帧重编一遍。
  void _onTabChanged() {
    if (!mounted) return;
    if (_tabController.index == _tabIndex) return;
    _tabIndex = _tabController.index;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _kugouCollectionsTab = ref
        .read(settingsControllerProvider)
        .enabledSources
        .contains(MusicPlatform.kugou);
    _tabController = TabController(
      length: _kugouCollectionsTab ? 3 : 1,
      vsync: this,
    );
    _tabController.addListener(_onTabChanged);
    _sourceFilter = _registeredPlatforms().length > 1
        ? ref.read(settingsControllerProvider).effectiveDefaultSource
        : null;
    // Actively pull cloud collections when the page opens (EchoMusic onMounted).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final lib = ref.read(mergedSourceLibraryProvider(_sourceFilter));
      if (!lib.loaded) {
        _loadLibrary();
      } else if (lib.likedTracks.isEmpty && lib.likedError.isEmpty) {
        _loadLiked();
      }
    });
  }

  Future<void> _loadLibrary() async {
    if (_sourceFilter != null) {
      await ref
          .read(sourceLibraryProvider(_sourceFilter!).notifier)
          .loadPlaylists();
    } else {
      for (final p in _registeredPlatforms()) {
        await ref.read(sourceLibraryProvider(p).notifier).loadPlaylists();
      }
    }
  }

  Future<void> _loadLiked() async {
    if (_sourceFilter != null) {
      await ref
          .read(sourceLibraryProvider(_sourceFilter!).notifier)
          .loadLikedTracks();
    } else {
      for (final p in _registeredPlatforms()) {
        await ref.read(sourceLibraryProvider(p).notifier).loadLikedTracks();
      }
    }
  }

  /// 已注册且**启用**的音源（源筛选条用）。设置里的整源开关在此过滤。
  List<MusicPlatform> _registeredPlatforms() {
    final enabled = ref.read(settingsControllerProvider).enabledSources;
    return musicSourceRegistry?.platforms.where(enabled.contains).toList() ??
        const [];
  }

  /// 当前筛选源有没有云端「我喜欢」可同步（[UserLibrarySource]）。
  /// B 站没有（方案 §5.3 #1）：不出登录引导，走空态文案。
  bool get _canSyncLikes {
    final f = _sourceFilter;
    if (f == null) return false;
    return musicSourceRegistry?.capability<UserLibrarySource>(f) != null;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  List<Track> _applyFilterAndSort(List<Track> source) {
    var result = source;
    final query = _searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((t) {
        final name = t.name.toLowerCase();
        final artist = t.artist.toLowerCase();
        final album = t.album.toLowerCase();
        return name.contains(query) ||
            artist.contains(query) ||
            album.contains(query);
      }).toList();
    } else {
      result = List.of(result);
    }

    switch (_sortType) {
      case LikesSortType.added:
        break;
      case LikesSortType.name:
        result.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        break;
      case LikesSortType.artist:
        result.sort(
          (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        );
        break;
    }

    return result;
  }

  List<ArtistBrief> _filterSingers(List<ArtistBrief> source) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return source;
    return source.where((s) => s.name.toLowerCase().contains(query)).toList();
  }

  List<AlbumBrief> _filterAlbums(List<AlbumBrief> source) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return source;
    return source.where((a) {
      return a.name.toLowerCase().contains(query) ||
          a.artist.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final localLikes = ref.watch(likesProvider);
    final player = ref.watch(playerControllerProvider);
    final library = ref.watch(mergedSourceLibraryProvider(_sourceFilter));
    final MusicPlatform accountPlatform =
        _sourceFilter ?? ref.watch(effectiveAccountSourceProvider);
    final accountLogged = isSourceLoggedIn(accountPlatform);
    // 整源开关变化时同步「歌手/专辑」Tab 的有无（用户在设置里关掉酷狗）。
    _syncTabController(
      ref
          .watch(settingsControllerProvider)
          .enabledSources
          .contains(MusicPlatform.kugou),
    );

    // Keep local heart cache in sync with cloud favorites.
    if (accountLogged && library.likedTracks.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(likesProvider.notifier).absorbCloudTracks(library.likedTracks);
      });
    }

    // 登录后只认云端「我喜欢」；本地红心仅作离线缓存/红心态，不拼进列表。
    final List<Track> songsSource = accountLogged
        ? library.likedTracks
        : (_sourceFilter == null
              ? [...localLikes, ...library.likedTracks]
              : localLikes.where((t) => t.platform == _sourceFilter).toList());

    final displayedSongs = _applyFilterAndSort(songsSource);
    final displayedSingers = _filterSingers(library.followedArtists);
    final displayedAlbums = _filterAlbums(library.favoritedAlbums);

    final platforms = _registeredPlatforms();

    // 筛选指向已停用的源（用户在设置里关掉了它）→ 回落到「全部」，
    // 否则列表空白且筛选条上没有可切回的入口。幂等修正，最多改一次。
    if (_sourceFilter != null && !platforms.contains(_sourceFilter)) {
      _sourceFilter = null;
    }

    // 云端 trackCount 可能先于列表到达；取两者较大值，避免「900 进、300 显示」。
    var songsCount = [
      songsSource.length,
      if (accountLogged) library.likedPlaylist?.trackCount ?? 0,
    ].reduce((a, b) => a > b ? a : b);

    final bool songsBusy = library.loadingLiked;

    return ArchivePageScaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: theme.body,
                decoration: InputDecoration(
                  hintText: _tabController.index == 0
                      ? context.l10n.souSuoGeMingGeShouZhuanJi
                      : (_tabController.index == 1
                            ? context.l10n.souSuoGuanZhuDeGeShou
                            : context.l10n.souSuoShouCangDeZhuanJiHuoGeShou),
                  hintStyle: theme.caption,
                  border: InputBorder.none,
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: context.l10n.qingKong,
                          icon: const Icon(Icons.clear_rounded, size: 20),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              )
            :  Text(context.l10n.woXiHuan),
        actions: [
          IconButton(
            icon: Icon(
              _isSearching ? Icons.close_rounded : Icons.search_rounded,
            ),
            tooltip: _isSearching ? context.l10n.guanBiSouSuo : context.l10n.souSuo,
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  _isSearching = false;
                  _searchController.clear();
                  _searchQuery = '';
                } else {
                  _isSearching = true;
                }
              });
            },
          ),
          if (_tabController.index == 0) ...[
            if (accountLogged)
              IconButton(
                icon: songsBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
                tooltip: context.l10n.shuaXinWoXiHuanGeQu,
                onPressed: songsBusy ? null : _refreshSongs,
              ),
            IconButton(
              icon: const Icon(Icons.sort_rounded),
              tooltip: context.l10n.paiXuFangShi,
              onPressed: () => showLikesSortPicker(context, _sortType, (t) {
                setState(() => _sortType = t);
              }),
            ),
          ] else if (_tabController.index == 1 && accountLogged)
            IconButton(
              icon: library.loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: context.l10n.shuaXinGuanZhuGeShou,
              onPressed: library.loading
                  ? null
                  : () => ref
                        .read(
                          sourceLibraryProvider(MusicPlatform.kugou).notifier,
                        )
                        .loadPlaylists(force: true),
            )
          else if (_tabController.index == 2 && accountLogged)
            IconButton(
              icon: library.loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: context.l10n.shuaXinShouCangZhuanJi,
              onPressed: library.loading
                  ? null
                  : () => ref
                        .read(
                          sourceLibraryProvider(MusicPlatform.kugou).notifier,
                        )
                        .loadPlaylists(force: true),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: TabBar(
            controller: _tabController,
            labelColor: theme.primary,
            unselectedLabelColor: theme.textSecondary,
            indicatorColor: theme.primary,
            indicatorSize: TabBarIndicatorSize.label,
            tabs: [
              Tab(text: context.l10n.geQu_2(songsCount)),
              // 这两个 Tab 只反映酷狗账号的云收藏，酷狗源关闭时没有可看的
              // 内容，整块隐藏而不是摆两个永远为 0 的空 Tab。
              if (_kugouCollectionsTab) ...[
                Tab(text: context.l10n.geShou_2(library.followedArtists.length)),
                Tab(text: context.l10n.zhuanJi_2(library.favoritedAlbums.length)),
              ],
            ],
          ),
        ),
      ),
      // 满宽：内容页统一不限宽，左右边缘与「我的」/「个人中心」/「播放历史」
      // 对齐（见 responsive.dart 的内容宽度约定）。
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: 歌曲（源筛选条 + 列表）
          _buildSongsTab(
            theme: theme,
            library: library,
            accountLogged: accountLogged,
            accountPlatform: accountPlatform,
            displayed: displayedSongs,
            totalCount: songsSource.length,
            player: player,
            platforms: platforms,
          ),
          // Tab 2/3: 歌手 / 专辑（酷狗账号口径，酷狗源关闭时随 Tab 一起隐藏）
          if (_kugouCollectionsTab) ...[
            _buildSingersTab(
              authLogged: accountLogged,
              singers: displayedSingers,
              totalCount: library.followedArtists.length,
              isLoading: library.loading && !library.loaded,
              error: library.error,
              theme: theme,
            ),
            _buildAlbumsTab(
              authLogged: accountLogged,
              albums: displayedAlbums,
              totalCount: library.favoritedAlbums.length,
              isLoading: library.loading && !library.loaded,
              error: library.error,
              theme: theme,
            ),
          ],
        ],
      ),
    );
  }

  /// 刷新当前源筛选下的「我喜欢」。
  Future<void> _refreshSongs() async {
    if (_sourceFilter != null) {
      await ref
          .read(sourceLibraryProvider(_sourceFilter!).notifier)
          .loadLikedTracks(force: true);
      return;
    }
    await Future.wait([
      for (final p in _registeredPlatforms())
        ref
            .read(sourceLibraryProvider(p).notifier)
            .loadLikedTracks(force: true),
    ]);
  }

  Widget _buildSongsTab({
    required List<Track> displayed,
    required int totalCount,
    required PlayerState player,
    required OvertoneTheme theme,
    required SourceLibraryState library,
    required bool accountLogged,
    required MusicPlatform accountPlatform,
    required List<MusicPlatform> platforms,
  }) {
    // 选中某源但未登录：给登录引导，而不是一个看不懂的空列表。
    //
    // 但**没有云端「我喜欢」的源不引导登录**（B 站，方案 §5.3 #1：
    // 红心只写本地）——直接落到下面 `_songsEmptyMessage` 的 bili 空态文案。
    // 门控看 [UserLibrarySource] 能力，不写 `platform == bili` 特判。
    if (_sourceFilter != null && !accountLogged && _canSyncLikes) {
      return _loginPrompt(
        theme: theme,
        icon: Icons.cloud_rounded,
        message: context.l10n.dengLuHouJiKeTongBuYunDuanWoXiHuan(accountPlatform.label),
        route: loginRouteFor(accountPlatform),
      );
    }

    final bool isLoading = library.loadingLiked;
    if (isLoading && totalCount == 0) {
      return const AsyncBody(
        loading: true,
        hasError: false,
        isEmpty: false,
        child: SizedBox.shrink(),
      );
    }

    final String error = library.likedError;

    if (totalCount == 0) {
      // 未登录时「重试」应当是去登录，而不是空转一次请求。
      // 没有登录入口的源（B 站 B3 落地前）退回普通刷新。
      final VoidCallback onRetry =
          !accountLogged && canLoginSource(accountPlatform)
          ? () => context.push(loginRouteFor(accountPlatform))
          : _refreshSongs;
      return AsyncBody(
        loading: false,
        hasError: error.isNotEmpty,
        isEmpty: true,
        emptyMessage: error.isNotEmpty
            ? error
            : _songsEmptyMessage(accountLogged),
        errorMessage: error.isEmpty ? context.l10n.jiaZaiShiBai : error,
        onRetry: onRetry,
        child: const SizedBox.shrink(),
      );
    }

    // 取不到详情的曲目：灰行 + 原因（搜索态不展示，避免干扰匹配结果）。
    final unavailable = _searchQuery.isEmpty
        ? library.likedUnavailable
        : const <UnavailableLikedTrack>[];

    return Column(
      children: [
        SourceFilterBar(
          platforms: platforms,
          selected: _sourceFilter,
          onSelect: (p) {
            // 切源同时改写全局默认源（「全部」不写），下个入口跟着走同一源。
            ref
                .read(settingsControllerProvider.notifier)
                .syncDefaultSourceFromFilter(p);
            setState(() => _sourceFilter = p);
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: _searchQuery.isNotEmpty
                    ? Text(
                        context.l10n.zhaoDaoShouGongShou(displayed.length, totalCount),
                        style: theme.caption,
                      )
                    : TextButton.icon(
                        onPressed: () => showLikesSortPicker(
                          context,
                          _sortType,
                          (t) => setState(() => _sortType = t),
                        ),
                        icon: Icon(
                          Icons.sort_rounded,
                          size: 16,
                          color: theme.textSecondary,
                        ),
                        label: Text(
                          context.l10n.shou_4(displayed.length, _sortType.label),
                          style: theme.caption,
                        ),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: displayed.isEmpty
                    ? null
                    : () {
                        ref
                            .read(playerControllerProvider.notifier)
                            .playQueue(displayed, startIndex: 0);
                        context.push('/player');
                      },
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label:  Text(context.l10n.boFangQuanBu),
              ),
            ],
          ),
        ),
        Expanded(
          child: displayed.isEmpty
              ? AsyncBody(
                  loading: false,
                  hasError: false,
                  isEmpty: true,
                  emptyMessage: context.l10n.weiZhaoDaoPiPeiDeGeQuHuanGeGuanJianCiShiShi,
                  onRetry: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  child: const SizedBox.shrink(),
                )
              : SmoothListViewBuilder(
                  itemCount: displayed.length + unavailable.length,
                  itemBuilder: (context, index) {
                    if (index >= displayed.length) {
                      return _UnavailableLikedTile(
                        item: unavailable[index - displayed.length],
                      );
                    }
                    final track = displayed[index];
                    // 红心只对酷狗曲目生效：网易侧取消红心的写口未实测，
                    // 误点会拿网易 songId 去打酷狗删曲（见接口文档 §五 F4/F5）。
                    final isKugou = track.platform == MusicPlatform.kugou;
                    final tile = TrackTile(
                      track: track,
                      index: index + 1,
                      showAlbum: true,
                      isPlaying:
                          player.current?.id == track.id && player.isPlaying,
                      showSource: _sourceFilter == null && platforms.length > 1,
                      onArtistTap: artistTapFor(context, track),
                      onTap: () {
                        ref
                            .read(playerControllerProvider.notifier)
                            .playQueue(displayed, startIndex: index);
                        context.push('/player');
                      },
                    );
                    // 非酷狗曲目没有可信的取消红心写口，保持跟原来一致（不给按钮）。
                    if (!isKugou) return tile;
                    return RemovableRow(
                      message: context.l10n.yiQuXiaoXiHuan,
                      onRemove: () =>
                          ref.read(likesProvider.notifier).removeTrack(track),
                      onUndo: () =>
                          ref.read(likesProvider.notifier).toggle(track),
                      builder: (context, requestRemove) => TrackTile(
                        track: track,
                        index: index + 1,
                        showAlbum: true,
                        isPlaying:
                            player.current?.id == track.id && player.isPlaying,
                        showSource:
                            _sourceFilter == null && platforms.length > 1,
                        trailing: IconButton(
                          tooltip: context.l10n.quXiaoXiHuan,
                          icon: Icon(
                            Icons.favorite_rounded,
                            color: theme.favorite,
                            size: 20,
                          ),
                          onPressed: requestRemove,
                        ),
                        onArtistTap: artistTapFor(context, track),
                        onTap: () {
                          ref
                              .read(playerControllerProvider.notifier)
                              .playQueue(displayed, startIndex: index);
                          context.push('/player');
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _songsEmptyMessage(bool accountLogged) {
    switch (_sourceFilter) {
      case MusicPlatform.netease:
        return context.l10n.wangYiYunWoXiHuanHaiMeiYouHongXinGeQuZaiWangYiYu;
      case MusicPlatform.bili:
        // B 站无云端「我喜欢」曲库，红心只写本地（方案 §5.3 #1）。
        return context.l10n.bZhanMeiYouYunDuanWoXiHuanHongXinZhiBaoCunZaiBen;
      case MusicPlatform.kugou:
      case null:
        return !accountLogged
            ? context.l10n.dengLuKuGouZhangHaoHouJiKeTongBuYunDuanWoXiHuan
            : context.l10n.haiMeiYouHongXinGeQuBoFangShiDianJiKeShouCangDao;
    }
  }

  /// 未登录某源时的统一引导（图标 + 文案 + 去登录）。
  Widget _loginPrompt({
    required OvertoneTheme theme,
    required IconData icon,
    required String message,
    required String route,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(OvertoneSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 48,
              color: theme.textSecondary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: OvertoneSpacing.md),
            Text(
              message,
              style: theme.caption.copyWith(fontSize: 15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: OvertoneSpacing.lg),
            FilledButton(
              onPressed: () => context.push(route),
              child:  Text(context.l10n.liJiDengLu),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingersTab({
    required bool authLogged,
    required List<ArtistBrief> singers,
    required int totalCount,
    required bool isLoading,
    required String error,
    required OvertoneTheme theme,
  }) {
    final archive = ArchiveSkinActive.of(context);
    if (!authLogged) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OvertoneSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.people_outline_rounded,
                size: 48,
                color: theme.textSecondary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: OvertoneSpacing.md),
              Text(
                context.l10n.dengLuKuGouZhangHaoHouJiKeTongBuGuanZhuDeGeShou,
                style: theme.caption.copyWith(fontSize: 15),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: OvertoneSpacing.lg),
              FilledButton(
                onPressed: () => context.push('/login'),
                child:  Text(context.l10n.liJiDengLu),
              ),
            ],
          ),
        ),
      );
    }

    if (isLoading) {
      // 与其它列表页同一套首屏骨架，不再裸转圈。
      return const AsyncBody(
        loading: true,
        hasError: false,
        isEmpty: false,
        child: SizedBox.shrink(),
      );
    }

    if (totalCount == 0) {
      return AsyncBody(
        loading: false,
        hasError: error.isNotEmpty,
        isEmpty: true,
        emptyMessage: error.isNotEmpty ? error : context.l10n.zanWuGuanZhuDeGeShouSouSuoGeShouBingDianJiGuanZh,
        errorMessage: error.isEmpty ? context.l10n.jiaZaiShiBai : error,
        onRetry: () => ref
            .read(sourceLibraryProvider(MusicPlatform.kugou).notifier)
            .loadPlaylists(force: true),
        child: const SizedBox.shrink(),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                _searchQuery.isNotEmpty
                    ? context.l10n.zhaoDaoWeiGongWei(singers.length, totalCount)
                    : context.l10n.gongWeiGuanZhuGeShou(totalCount),
                style: theme.caption,
              ),
            ],
          ),
        ),
        Expanded(
          child: singers.isEmpty
              ? AsyncBody(
                  loading: false,
                  hasError: false,
                  isEmpty: true,
                  emptyMessage: context.l10n.weiZhaoDaoPiPeiDeGeShou,
                  onRetry: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  child: const SizedBox.shrink(),
                )
              : SmoothListViewBuilder(
                  itemCount: singers.length,
                  itemBuilder: (context, index) {
                    final singer = singers[index];
                    final desc = singer.sourceDesc.isNotEmpty
                        ? singer.sourceDesc
                        : context.l10n.geShou;
                    final sub = singer.songCount > 0
                        ? context.l10n.shouDanQu(desc, singer.songCount)
                        : desc;
                    return Container(
                      decoration: archive
                          ? BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: ArchiveChrome.lineStrong(theme),
                                ),
                              ),
                            )
                          : null,
                      child: ListTile(
                        leading: CoverHero(
                          tag: OvertoneHeroTags.artistAvatar(singer.id),
                          seed: singer.avatarUrl.isNotEmpty
                              ? singer.avatarUrl
                              : singer.id,
                          size: 48,
                          radius: archive ? 0 : 999,
                          child: singer.avatarUrl.isEmpty
                              ? Icon(
                                  Icons.person_rounded,
                                  color: OvertoneTheme.of(context).onCoverMuted,
                                )
                              : null,
                        ),
                        title: Text(
                          singer.name,
                          style: theme.body.copyWith(
                            letterSpacing: archive ? 0.3 : null,
                          ),
                        ),
                        subtitle: Text(
                          sub,
                          style: theme.caption.copyWith(
                            letterSpacing: archive ? 0.4 : null,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: theme.textSecondary,
                        ),
                        onTap: () => context.push('/artist/${singer.id}'),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAlbumsTab({
    required bool authLogged,
    required List<AlbumBrief> albums,
    required int totalCount,
    required bool isLoading,
    required String error,
    required OvertoneTheme theme,
  }) {
    final archive = ArchiveSkinActive.of(context);
    if (!authLogged) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OvertoneSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.album_rounded,
                size: 48,
                color: theme.textSecondary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: OvertoneSpacing.md),
              Text(
                context.l10n.dengLuKuGouZhangHaoHouJiKeTongBuShouCangDeZhuanJ,
                style: theme.caption.copyWith(fontSize: 15),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: OvertoneSpacing.lg),
              FilledButton(
                onPressed: () => context.push('/login'),
                child:  Text(context.l10n.liJiDengLu),
              ),
            ],
          ),
        ),
      );
    }

    if (isLoading) {
      // 与其它列表页同一套首屏骨架，不再裸转圈。
      return const AsyncBody(
        loading: true,
        hasError: false,
        isEmpty: false,
        child: SizedBox.shrink(),
      );
    }

    if (totalCount == 0) {
      return AsyncBody(
        loading: false,
        hasError: error.isNotEmpty,
        isEmpty: true,
        emptyMessage: error.isNotEmpty ? error : context.l10n.zanWuShouCangDeZhuanJiZaiZhuanJiXiangQingZhongDi,
        errorMessage: error.isEmpty ? context.l10n.jiaZaiShiBai : error,
        onRetry: () => ref
            .read(sourceLibraryProvider(MusicPlatform.kugou).notifier)
            .loadPlaylists(force: true),
        child: const SizedBox.shrink(),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
            OvertoneSpacing.lg,
            OvertoneSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                _searchQuery.isNotEmpty
                    ? context.l10n.zhaoDaoZhangGongZhang(albums.length, totalCount)
                    : context.l10n.gongZhangShouCangZhuanJi(totalCount),
                style: theme.caption,
              ),
            ],
          ),
        ),
        Expanded(
          child: albums.isEmpty
              ? AsyncBody(
                  loading: false,
                  hasError: false,
                  isEmpty: true,
                  emptyMessage: context.l10n.weiZhaoDaoPiPeiDeZhuanJi,
                  onRetry: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  child: const SizedBox.shrink(),
                )
              : SmoothListViewBuilder(
                  itemCount: albums.length,
                  itemBuilder: (context, index) {
                    final album = albums[index];
                    final sub =
                        album.trackCount > 0
            ? context.l10n
                  .yiShuRenJiShou(album.artist, album.trackCount)
            : album.artist;
                    return Container(
                      decoration: archive
                          ? BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: ArchiveChrome.lineStrong(theme),
                                ),
                              ),
                            )
                          : null,
                      child: ListTile(
                        leading: CoverHero(
                          tag: OvertoneHeroTags.albumCover(album.id),
                          seed: album.coverUrl.isNotEmpty
                              ? album.coverUrl
                              : album.id,
                          size: 48,
                          radius: archive ? 0 : OvertoneRadius.card,
                          child: album.coverUrl.isEmpty
                              ? Icon(
                                  Icons.album_rounded,
                                  color: OvertoneTheme.of(context).onCoverMuted,
                                )
                              : null,
                        ),
                        title: Text(
                          album.name,
                          style: theme.body.copyWith(
                            letterSpacing: archive ? 0.3 : null,
                          ),
                        ),
                        subtitle: Text(
                          sub,
                          style: theme.caption.copyWith(
                            letterSpacing: archive ? 0.4 : null,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: theme.textSecondary,
                        ),
                        onTap: () => context.push('/album/${album.id}'),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
