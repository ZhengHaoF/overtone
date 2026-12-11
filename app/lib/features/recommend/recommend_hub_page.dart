import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/catalog_models.dart';
import '../../core/models/style_recommend.dart';
import '../../core/models/track.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/music_source.dart';
import '../../core/source/registry.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/hero_tags.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../core/theme/responsive.dart';
import '../../shared/widgets/archive_chrome.dart';
import '../../data/repositories/recommend_repository.dart'
    show RecommendRepository;
import '../../features/auth/auth_controller.dart';
import '../../features/player/player_controller.dart';
import '../../features/settings/settings_controller.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/overtone_clickable.dart';
import '../../shared/widgets/overtone_h_scroll.dart';
import '../../shared/widgets/smooth_scroll.dart';
import 'package:overtone/l10n/l10n.dart';

/// 为你推荐聚合页（对齐 EchoMusic Home.vue「为您推荐」信息架构）。
///
/// 区块独立加载、诚实空态/错误，不造假数据；每日推荐仍走 `/daily` 专页。
class RecommendHubPage extends ConsumerStatefulWidget {
  const RecommendHubPage({super.key});

  @override
  ConsumerState<RecommendHubPage> createState() => _RecommendHubPageState();
}

class _Sec<T> {
  _Sec({this.data, this.loading = true, this.error = ''});

  T? data;
  bool loading;
  String error;
}

class _RecommendHubPageState extends ConsumerState<RecommendHubPage> {
  /// 当前音源；`null` = 无可用源（均未注册 / 未启用 / 都不具备本页能力）。
  MusicPlatform? _source;

  // 「风格」：酷狗是歌曲流（`everyday_style_recommend` 专属链路，无能力契约）；
  // 网易退化为「风格歌单」（标签 chips + 歌单网格，复用 [PlaylistCatalogSource]）。
  _Sec<StyleRecommendResult> _style = _Sec(loading: true);
  List<PlaylistTagGroup> _styleTags = const [];
  PlaylistTag? _activeStyleTag;
  List<PlaylistBrief> _stylePlaylists = const [];
  bool _stylePlaylistsLoading = true;
  String _stylePlaylistsError = '';

  // 「推荐歌单」「编辑精选」：按 [RecommendFeedSource] 能力分发。
  _Sec<List<PlaylistBrief>> _playlists = _Sec(loading: true);
  _Sec<List<PlaylistBrief>> _editorial = _Sec(loading: true);

  final Set<String> _selectedTagIds = <String>{};
  String _activeGroupName = '';
  String _playlistCategoryId = '0';
  int _styleRequestId = 0;
  int _stylePlaylistRequestId = 0;
  int _playlistRequestId = 0;
  int _editorialRequestId = 0;

  @override
  void initState() {
    super.initState();
    _source = _resolveSource(_availableSources());
    _loadAll();
  }

  void _loadAll() {
    _loadStyle();
    _loadPlaylists();
    _loadEditorial();
  }

  T? _capability<T>(MusicPlatform? platform) =>
      platform == null ? null : musicSourceRegistry?.capability<T>(platform);

  /// 已注册、已启用且具备「推荐聚合」能力的音源（本页三块内容都依赖它）。
  List<MusicPlatform> _availableSources() {
    final registry = musicSourceRegistry;
    if (registry == null) return const [];
    final enabled = ref.read(settingsControllerProvider).enabledSources;
    return registry.platforms
        .where(
          (p) =>
              enabled.contains(p) &&
              registry.capability<RecommendFeedSource>(p) != null,
        )
        .toList();
  }

  /// 首选项是设置里的「默认源」；不可用时退首个可用源。
  MusicPlatform? _resolveSource(List<MusicPlatform> available) {
    if (available.isEmpty) return null;
    final preferred = ref
        .read(settingsControllerProvider)
        .effectiveDefaultSource;
    return available.contains(preferred) ? preferred : available.first;
  }

  /// 「风格」是否退化为歌单形态：有 [StyleStreamSource] 走歌曲流，否则走风格歌单。
  bool get _styleAsPlaylists => _capability<StyleStreamSource>(_source) == null;

  String _errorText(Object e, String fallback) =>
      e is SourceFailure && e.message.isNotEmpty ? e.message : fallback;

  void _switchTo(MusicPlatform platform) {
    if (platform == _source) return;
    setState(() {
      _source = platform;
      _resetData();
    });
    _loadAll();
  }

  /// 切源必须清缓存：标签 id / 歌单 id / 曲目 id 都是各源私有的，混用会串源；
  /// 同时递增请求号，把在途的旧响应全部作废。
  void _resetData() {
    _style = _Sec(loading: true);
    _styleTags = const [];
    _activeStyleTag = null;
    _stylePlaylists = const [];
    _stylePlaylistsLoading = true;
    _stylePlaylistsError = '';
    _playlists = _Sec(loading: true);
    _editorial = _Sec(loading: true);
    _selectedTagIds.clear();
    _activeGroupName = '';
    _playlistCategoryId = '0';
    _styleRequestId++;
    _stylePlaylistRequestId++;
    _playlistRequestId++;
    _editorialRequestId++;
  }

  /// 风格板块入口：酷狗走歌曲流，其余源走风格歌单。
  Future<void> _loadStyle({bool useSelectedTags = false}) {
    if (_styleAsPlaylists) return _loadStylePlaylists(reloadTags: true);
    return _loadKugouStyle(useSelectedTags: useSelectedTags);
  }

  Future<void> _loadKugouStyle({bool useSelectedTags = false}) async {
    final styleSrc = _capability<StyleStreamSource>(_source);
    if (styleSrc == null) return;
    final requestId = ++_styleRequestId;
    setState(() {
      _style = _Sec(loading: true);
    });
    final tagids = useSelectedTags ? _selectedTagIds.join(',') : '';
    final result = await styleSrc.fetchStyleRecommend(tagIds: tagids);
    if (!mounted || requestId != _styleRequestId) return;
    setState(() {
      _style = _Sec(
        data: result,
        loading: false,
        error: result.tracks.isEmpty && result.groups.isEmpty
            ? result.error
            : '',
      );
      final groups = result.groups;
      if (groups.isNotEmpty) {
        if (_activeGroupName.isEmpty ||
            !groups.any((g) => g.name == _activeGroupName)) {
          _activeGroupName = groups.first.name;
        }
        if (!useSelectedTags && _selectedTagIds.isEmpty) {
          for (final g in groups) {
            for (final t in g.child) {
              if (t.isDefault) _selectedTagIds.add(t.id);
            }
          }
        }
      }
    });
  }

  /// 非酷狗源的「风格歌单」：一次取标签，之后切换标签只重取歌单。
  Future<void> _loadStylePlaylists({bool reloadTags = false}) async {
    final source = _source;
    final catalog = _capability<PlaylistCatalogSource>(source);
    if (catalog == null) return;
    final requestId = ++_stylePlaylistRequestId;
    setState(() {
      _stylePlaylistsLoading = true;
      _stylePlaylistsError = '';
    });

    if (reloadTags || _styleTags.isEmpty) {
      List<PlaylistTagGroup> tags;
      try {
        tags = await catalog.playlistTagGroups();
      } catch (_) {
        // 标签拿不到不挡歌单：下面用该源默认分类（空串）兜底。
        tags = const [];
      }
      if (!mounted || requestId != _stylePlaylistRequestId) return;
      setState(() {
        _styleTags = tags;
        final current = _activeStyleTag?.id;
        final flat = [for (final g in tags) ...g.child];
        if (flat.isNotEmpty &&
            (current == null || !flat.any((t) => t.id == current))) {
          _activeStyleTag = flat.first;
        }
      });
    }

    List<PlaylistBrief> playlists = const [];
    var error = '';
    try {
      playlists = await catalog.categoryPlaylists(
        cat: _activeStyleTag?.id ?? '',
        pageSize: 30,
      );
    } catch (e) {
      error = _errorText(
        e,
        l10n.fengGeGeDanJiaZaiShiBaiQingJianChaWangLuoHouChon,
      );
    }
    if (!mounted || requestId != _stylePlaylistRequestId) return;
    setState(() {
      _stylePlaylists = playlists;
      _stylePlaylistsLoading = false;
      _stylePlaylistsError = error;
    });
  }

  Future<void> _loadPlaylists() async {
    final feed = _capability<RecommendFeedSource>(_source);
    if (feed == null) return;
    final requestId = ++_playlistRequestId;
    final cat = _playlistCategoryId;
    setState(() {
      _playlists = _Sec(loading: true);
    });
    List<PlaylistBrief> items = const [];
    var error = '';
    try {
      items = await feed.recommendPlaylists(cat: cat);
    } catch (e) {
      error = _errorText(
        e,
        l10n.tuiJianGeDanJiaZaiShiBaiQingJianChaWangLuoHouCho,
      );
    }
    if (!mounted || requestId != _playlistRequestId) return;
    setState(() {
      _playlists = _Sec(
        data: items,
        loading: false,
        error: items.isEmpty ? error : '',
      );
    });
  }

  Future<void> _loadEditorial() async {
    final feed = _capability<RecommendFeedSource>(_source);
    if (feed == null) return;
    final requestId = ++_editorialRequestId;
    setState(() {
      _editorial = _Sec(loading: true);
    });
    List<PlaylistBrief> items = const [];
    var error = '';
    try {
      items = await feed.editorialPlaylists();
    } catch (e) {
      error = _errorText(
        e,
        l10n.bianJiJingXuanJiaZaiShiBaiQingJianChaWangLuoHouC,
      );
    }
    if (!mounted || requestId != _editorialRequestId) return;
    setState(() {
      _editorial = _Sec(
        data: items,
        loading: false,
        error: items.isEmpty ? error : '',
      );
    });
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadStyle(useSelectedTags: _selectedTagIds.isNotEmpty),
      _loadPlaylists(),
      _loadEditorial(),
    ]);
  }

  void _toggleStyleTag(StyleTag tag) {
    setState(() {
      if (!_selectedTagIds.remove(tag.id)) {
        _selectedTagIds.add(tag.id);
      }
    });
    _loadKugouStyle(useSelectedTags: true);
  }

  void _selectStyleTag(PlaylistTag tag) {
    if (_activeStyleTag?.id == tag.id) return;
    setState(() => _activeStyleTag = tag);
    _loadStylePlaylists();
  }

  List<Track> get _styleTracks => _style.data?.tracks ?? const [];

  String get _styleSummary {
    if (_selectedTagIds.isEmpty) return context.l10n.moRenTuiJian;
    final names = <String>[];
    for (final g in _style.data?.groups ?? const <StyleTagGroup>[]) {
      for (final t in g.child) {
        if (_selectedTagIds.contains(t.id)) names.add(t.name);
      }
    }
    return names.isEmpty ? l10n.moRenTuiJian : names.join(' / ');
  }

  void _playStyleAll() {
    final tracks = _styleTracks;
    if (tracks.isEmpty) return;
    ref
        .read(playerControllerProvider.notifier)
        .playQueue(tracks, startIndex: 0);
    context.push('/player');
  }

  /// 非酷狗源必须带 `?src=`，详情页据此按源取数（同 common.dart `artistTapFor`）。
  String _playlistRoute(PlaylistBrief playlist) {
    final src = playlist.platform == MusicPlatform.kugou
        ? ''
        : '?src=${playlist.platform.wireName}';
    return '/playlist/${playlist.id}$src';
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final player = ref.watch(playerControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final settings = ref.watch(settingsControllerProvider);

    ref.listen(authControllerProvider, (prev, next) {
      final wasLogged = prev?.isLogged ?? false;
      if (!wasLogged && next.isLogged) {
        _refreshAll();
      }
    });

    // 设置里改动整源开关后回到本页：可用源变了就切源并清缓存重取。
    ref.listen(settingsControllerProvider, (prev, next) {
      if (prev?.enabledSources == next.enabledSources) return;
      final avail = _availableSources();
      if (avail.isEmpty) {
        if (_source != null) {
          setState(() {
            _source = null;
            _resetData();
          });
        }
        return;
      }
      if (_source == null || !avail.contains(_source)) {
        _switchTo(_resolveSource(avail) ?? avail.first);
      }
    });

    final hour = DateTime.now().hour;
    final greeting = switch (hour) {
      < 6 => context.l10n.lingChenHao,
      < 9 => context.l10n.zaoShangHao,
      < 12 => context.l10n.shangWuHao,
      < 14 => context.l10n.zhongWuHao,
      < 18 => context.l10n.xiaWuHao,
      _ => context.l10n.wanShangHao,
    };

    final styleTracks = _styleTracks;
    final styleGroups = _style.data?.groups ?? const <StyleTagGroup>[];
    final playlistItems = _playlists.data ?? const <PlaylistBrief>[];
    final editorialItems = _editorial.data ?? const <PlaylistBrief>[];

    // 整源开关：所有可用源都被停用/未注册 → 整页停用空态
    // （区别于「源可用但板块无数据」的板块级空态）。
    final available = _availableSources();
    final active = _source ?? (available.isEmpty ? null : available.first);
    // EVA 皮肤下 Scaffold 保持透明，让人物线稿与网格从页面底色里透出来。
    final transparentForEva = ArchiveSkinActive.skinOf(context).isEva;
    if (active == null) {
      return Scaffold(
        backgroundColor: transparentForEva ? Colors.transparent : null,
        appBar: AppBar(title: Text(context.l10n.weiNiTuiJian)),
        body: SourceDisabledView(platform: settings.effectiveDefaultSource),
      );
    }

    // 有「风格歌曲流」能力的源走歌曲流；其余退化为「风格歌单」。
    final styleAsPlaylists = _capability<StyleStreamSource>(active) == null;

    return Scaffold(
      backgroundColor: transparentForEva ? Colors.transparent : null,
      appBar: AppBar(
        title: Text(context.l10n.weiNiTuiJian),
        actions: [
          if (!auth.isLogged)
            TextButton(
              onPressed: () => context.push('/login'),
              child: Text(context.l10n.dengLu),
            ),
        ],
      ),
      body: Column(
        children: [
          if (available.length > 1)
            SourceFilterBar(
              platforms: available,
              selected: active,
              showAll: false,
              onSelect: (p) {
                // 切源同时改写全局默认源（「全部」不写），下个入口跟着走同一源。
                ref
                    .read(settingsControllerProvider.notifier)
                    .syncDefaultSourceFromFilter(p);
                if (p != null) _switchTo(p);
              },
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: SmoothCustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        OvertoneSpacing.lg,
                        OvertoneSpacing.md,
                        OvertoneSpacing.lg,
                        OvertoneSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            auth.isLogged
                                ? greeting
                                : context.l10n.weiNiTuiJian,
                            style: theme.greeting,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.l10n.youCiKaiQiHaoXinQing,
                            style: theme.caption,
                          ),
                          const SizedBox(height: OvertoneSpacing.lg),
                          const _FeatureEntryRow(),
                        ],
                      ),
                    ),
                  ),

                  // 风格：酷狗 = 风格歌曲流；其余源 = 风格歌单
                  SliverToBoxAdapter(
                    child: SectionHeader(
                      title: styleAsPlaylists
                          ? context.l10n.fengGeGeDan
                          : context.l10n.fengGeTuiJian,

                      actionLabel: styleAsPlaylists || styleTracks.isEmpty
                          ? null
                          : context.l10n.boFangQuanBu,
                      onAction: styleAsPlaylists || styleTracks.isEmpty
                          ? null
                          : _playStyleAll,
                    ),
                  ),
                  if (styleAsPlaylists)
                    ..._stylePlaylistSlivers()
                  else
                    SliverToBoxAdapter(
                      child: _StylePanel(
                        loading: _style.loading,
                        error: _style.error,
                        groups: styleGroups,
                        activeGroupName: _activeGroupName,
                        selectedTagIds: _selectedTagIds,
                        summary: _styleSummary,
                        tracks: styleTracks,
                        isPlaying: (track) =>
                            player.current?.id == track.id && player.isPlaying,
                        onGroupTap: (name) =>
                            setState(() => _activeGroupName = name),
                        onTagTap: _toggleStyleTag,
                        onRetry: () => _loadStyle(
                          useSelectedTags: _selectedTagIds.isNotEmpty,
                        ),
                        onTrackTap: (index) {
                          ref
                              .read(playerControllerProvider.notifier)
                              .playQueue(styleTracks, startIndex: index);
                          context.push('/player');
                        },
                      ),
                    ),

                  // 推荐歌单
                  SliverToBoxAdapter(
                    child: SectionHeader(title: context.l10n.tuiJianGeDan),
                  ),
                  // 分类 chips 是酷狗口径（categoryid）；网易个性推荐无分类维度。
                  if (!styleAsPlaylists)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvertoneSpacing.lg,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final cat
                                  in RecommendRepository
                                      .recommendPlaylistCategories)
                                ChoiceChip(
                                  label: Text(cat.label),
                                  selected: _playlistCategoryId == cat.id,
                                  onSelected: (_) {
                                    if (_playlistCategoryId == cat.id) return;
                                    setState(
                                      () => _playlistCategoryId = cat.id,
                                    );
                                    _loadPlaylists();
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ..._playlistSlivers(
                    loading: _playlists.loading,
                    error: _playlists.error,
                    items: playlistItems,
                    onRetry: _loadPlaylists,
                    emptyMessage: context.l10n.zanWuTuiJianGeDan,
                  ),

                  // 编辑精选
                  SliverToBoxAdapter(
                    child: SectionHeader(title: context.l10n.bianJiJingXuan),
                  ),
                  ..._playlistSlivers(
                    loading: _editorial.loading,
                    error: _editorial.error,
                    items: editorialItems,
                    onRetry: _loadEditorial,
                    emptyMessage: context.l10n.zanWuBianJiJingXuan,
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 140)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 非酷狗源「风格歌单」：标签 chips + 歌单网格（对齐探索发现「歌单」Tab 形态）。
  List<Widget> _stylePlaylistSlivers() {
    final tags = [
      for (final g in _styleTags)
        for (final t in g.child)
          ChoiceChip(
            label: Text(t.name),
            selected: _activeStyleTag?.id == t.id,
            onSelected: (_) => _selectStyleTag(t),
          ),
    ];
    return [
      if (tags.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OvertoneSpacing.lg,
              0,
              OvertoneSpacing.lg,
              OvertoneSpacing.md,
            ),
            child: Wrap(spacing: 8, runSpacing: 8, children: tags),
          ),
        ),
      ..._playlistSlivers(
        loading: _stylePlaylistsLoading,
        error: _stylePlaylistsError,
        items: _stylePlaylists,
        onRetry: () => _loadStylePlaylists(),
        emptyMessage: context.l10n.zanWuFengGeGeDan,
      ),
    ];
  }

  List<Widget> _playlistSlivers({
    required bool loading,
    required String error,
    required List<PlaylistBrief> items,
    required VoidCallback onRetry,
    String? emptyMessage,
  }) {
    final emptyText = emptyMessage ?? l10n.zanWuNeiRong;
    if (loading) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(OvertoneSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (items.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _SectionStatus(
            message: error.isEmpty ? emptyText : error,
            onRetry: onRetry,
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvertoneSpacing.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                  ? constraints.maxWidth
                  : MediaQuery.sizeOf(context).width - OvertoneSpacing.lg * 2;
              final grid = coverGridDelegateForWidth(
                context,
                contentWidth,
                preferredExtent: kDesktopCoverExtent,
                mobileAspectRatio: 0.72,
                desktopAspectRatio: 0.72,
                mainAxisSpacing: OvertoneSpacing.lg,
                crossAxisSpacing: OvertoneSpacing.lg,
                maxColumns: 10,
              );
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                gridDelegate: grid,
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final playlist = items[index];
                  return PlaylistCard(
                    playlist: playlist,
                    width: double.infinity,
                    // 多源时给封面角标标明歌单来自哪个源（单源靠页头/底部小字）。
                    platform: _availableSources().length > 1 ? _source : null,
                    onTap: () =>
                        context.push(_playlistRoute(playlist), extra: playlist),
                  );
                },
              );
            },
          ),
        ),
      ),
    ];
  }
}

class _FeatureEntryRow extends StatelessWidget {
  const _FeatureEntryRow();

  @override
  Widget build(BuildContext context) {
    final day = DateTime.now().day.toString();
    return Row(
      children: [
        Expanded(
          child: _FeatureCard(
            key: const ValueKey('hub_daily_card'),
            badge: day,
            heroTag: OvertoneHeroTags.dailyRecommendBadge,
            title: context.l10n.meiRiTuiJian,
            subtitle: context.l10n.weiNiLiangShenDingZhi,
            usePrimary: true,
            onTap: () => context.push('/daily'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _FeatureCard(
            key: const ValueKey('hub_rank_card'),
            badge: 'TOP',
            title: context.l10n.paiHangBang,
            subtitle: context.l10n.shiShiReMenQuShi,
            usePrimary: false,
            onTap: () => context.push('/ranks'),
          ),
        ),
      ],
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.usePrimary,
    this.heroTag,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final bool usePrimary;
  final String? heroTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    // 单主色体系：只有强调卡用主色，其余用中性面 + 主文字色区分。
    final badgeBg = archive
        ? (usePrimary ? theme.textPrimary : Colors.transparent)
        : (usePrimary ? theme.primary : theme.surfaceElevated);
    final badgeFg = archive
        ? (usePrimary ? theme.surface : theme.textPrimary)
        : (usePrimary ? Colors.white : theme.textPrimary);

    final badgeContainer = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(archive ? 0 : OvertoneRadius.tile),
        color: badgeBg,
        border: archive && !usePrimary
            ? Border.all(color: ArchiveChrome.lineStrong(theme))
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        badge,
        style: TextStyle(
          color: badgeFg,
          fontSize: badge.length > 2 ? 12 : 16,
          fontWeight: FontWeight.w800,
          letterSpacing: archive ? 0.6 : -0.4,
          decoration: TextDecoration.none,
        ),
      ),
    );

    final badgeWidget = (heroTag != null && heroTag!.isNotEmpty)
        ? Hero(
            tag: heroTag!,
            flightShuttleBuilder:
                heroTag == OvertoneHeroTags.dailyRecommendBadge
                ? OvertoneHeroTags.dailyRecommendBadgeFlightShuttle
                : null,
            child: Material(
              type: MaterialType.transparency,
              child: badgeContainer,
            ),
          )
        : badgeContainer;

    return Material(
      color: theme.surface,
      borderRadius: BorderRadius.circular(archive ? 0 : OvertoneRadius.card),
      child: OvertoneClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(archive ? 0 : OvertoneRadius.card),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              archive ? 0 : OvertoneRadius.card,
            ),
            border: Border.all(
              color: archive ? ArchiveChrome.lineStrong(theme) : theme.divider,
            ),
          ),
          child: Row(
            children: [
              badgeWidget,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.body.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        letterSpacing: archive ? 0.3 : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.caption.copyWith(
                        letterSpacing: archive ? 0.4 : null,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    archive ? 0 : OvertoneRadius.tag,
                  ),
                  color: archive
                      ? Colors.transparent
                      : theme.textSecondary.withValues(alpha: 0.12),
                  border: archive
                      ? Border.all(color: ArchiveChrome.lineStrong(theme))
                      : null,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: theme.textSecondary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StylePanel extends StatefulWidget {
  const _StylePanel({
    required this.loading,
    required this.error,
    required this.groups,
    required this.activeGroupName,
    required this.selectedTagIds,
    required this.summary,
    required this.tracks,
    required this.isPlaying,
    required this.onGroupTap,
    required this.onTagTap,
    required this.onRetry,
    required this.onTrackTap,
  });

  final bool loading;
  final String error;
  final List<StyleTagGroup> groups;
  final String activeGroupName;
  final Set<String> selectedTagIds;
  final String summary;
  final List<Track> tracks;
  final bool Function(Track track) isPlaying;
  final ValueChanged<String> onGroupTap;
  final ValueChanged<StyleTag> onTagTap;
  final VoidCallback onRetry;
  final ValueChanged<int> onTrackTap;

  @override
  State<_StylePanel> createState() => _StylePanelState();
}

class _StylePanelState extends State<_StylePanel> {
  /// 标签区默认折叠，只显示已选中的那几个；点标题行的「展开」看全部。
  bool _tagsExpanded = false;

  StyleTagGroup? get _active {
    for (final g in widget.groups) {
      if (g.name == widget.activeGroupName) return g;
    }
    return widget.groups.isEmpty ? null : widget.groups.first;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);

    if (widget.loading && widget.tracks.isEmpty && widget.groups.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(OvertoneSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (widget.error.isNotEmpty &&
        widget.tracks.isEmpty &&
        widget.groups.isEmpty) {
      return _SectionStatus(message: widget.error, onRetry: widget.onRetry);
    }

    final active = _active;
    final allTags = active?.child ?? const <StyleTag>[];
    final selectedTags = allTags
        .where((tag) => widget.selectedTagIds.contains(tag.id))
        .toList(growable: false);
    // 折叠态只留已选中的标签，没选中就整块不出现——十几个标签铺开会把下面的
    // 歌单顶出屏幕，这才是「太丑」的根因。
    final tags = _tagsExpanded ? allTags : selectedTags;
    final canToggle = _tagsExpanded
        ? allTags.isNotEmpty
        : allTags.length > selectedTags.length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OvertoneSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(
                archive ? 0 : OvertoneRadius.card,
              ),
              border: Border.all(
                color: archive
                    ? ArchiveChrome.lineStrong(theme)
                    : theme.divider,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 16, color: theme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.summary,
                        style: theme.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (canToggle)
                      InkWell(
                        key: const ValueKey('style-tag-toggle'),
                        borderRadius: BorderRadius.circular(OvertoneRadius.tag),
                        onTap: () =>
                            setState(() => _tagsExpanded = !_tagsExpanded),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8, right: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _tagsExpanded
                                    ? context.l10n.shouQi
                                    : context.l10n.zhanKai,
                                style: theme.caption.copyWith(
                                  color: theme.primary,
                                ),
                              ),
                              Icon(
                                _tagsExpanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: theme.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (widget.groups.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 34,
                    child: OvertoneHScroll(
                      fadeEdges: false,
                      builder: (context, controller, _) => ListView.separated(
                        controller: controller,
                        scrollDirection: Axis.horizontal,
                        itemCount: widget.groups.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final g = widget.groups[index];
                          final selected = active?.name == g.name;
                          return ChoiceChip(
                            label: Text(g.name),
                            selected: selected,
                            onSelected: (_) => widget.onGroupTap(g.name),
                            visualDensity: VisualDensity.compact,
                          );
                        },
                      ),
                    ),
                  ),
                ],
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final tag in tags)
                          FilterChip(
                            label: Text(tag.name),
                            selected: widget.selectedTagIds.contains(tag.id),
                            onSelected: (_) => widget.onTagTap(tag),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: OvertoneSpacing.md),
          if (widget.loading && widget.tracks.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(OvertoneSpacing.lg),
                child: CircularProgressIndicator(),
              ),
            )
          else if (widget.tracks.isEmpty)
            _SectionStatus(
              message: widget.error.isEmpty
                  ? context.l10n.zanWuFengGeTuiJian
                  : widget.error,
              onRetry: widget.onRetry,
            )
          else
            for (var i = 0; i < widget.tracks.length; i++)
              Builder(
                builder: (context) {
                  final track = widget.tracks[i];
                  return TrackTile(
                    track: track,
                    isPlaying: widget.isPlaying(track),
                    onArtistTap: artistTapFor(context, track),
                    onTap: () => widget.onTrackTap(i),
                  );
                },
              ),
        ],
      ),
    );
  }
}

class _SectionStatus extends StatelessWidget {
  const _SectionStatus({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvertoneSpacing.lg,
        vertical: OvertoneSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: theme.caption),
          if (onRetry != null) ...[
            const SizedBox(height: OvertoneSpacing.sm),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: Text(context.l10n.chongShi),
            ),
          ],
        ],
      ),
    );
  }
}
