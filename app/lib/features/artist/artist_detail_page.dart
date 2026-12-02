import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/catalog_models.dart';
import '../../core/models/mv_models.dart';
import '../../core/models/track.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/registry.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../features/player/player_controller.dart';
import '../../shared/widgets/archive_chrome.dart';
import '../../shared/widgets/async_body.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/cover_box.dart';
import '../../shared/widgets/duration_badge.dart';
import '../../core/theme/hero_tags.dart';
import '../../core/theme/overtone_theme.dart';
import '../../shared/widgets/overtone_h_scroll.dart';
import '../../shared/widgets/smooth_scroll.dart';
import '../../shared/widgets/subscribe_button.dart';
import 'package:overtone/l10n/l10n.dart';

class ArtistDetailPage extends ConsumerStatefulWidget {
  const ArtistDetailPage({
    super.key,
    required this.id,
    this.platform = MusicPlatform.kugou,
  });

  final String id;

  /// 深链平台（路由 `?src=` 分发）：网易歌手 id 是纯数字，两侧接口不同。
  final MusicPlatform platform;

  @override
  ConsumerState<ArtistDetailPage> createState() => _ArtistDetailPageState();
}

class _ArtistDetailPageState extends ConsumerState<ArtistDetailPage> {
  ArtistDetail? _artist;
  bool _loading = true;
  String _error = '';

  final List<Track> _songs = [];
  bool _loadingSongs = true;
  bool _loadingMore = false;
  String _songsError = '';
  int _songPage = 0;
  int _songTotal = 0;
  bool _hasMore = false;
  ArtistSongSort _songSort = ArtistSongSort.hot;
  int _songFetchToken = 0;

  final List<MvBrief> _mvs = [];
  bool _loadingMvs = false;
  final List<PlaylistBrief> _contents = [];
  bool _loadingContents = false;
  bool _moreContents = false;
  String _contentsError = '';
  int _contentPage = 0;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _songFetchToken++;
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadDetail(),
      _loadSongs(reset: true),
      _loadMvs(),
      _loadContents(),
    ]);
  }

  Future<void> _loadContents() async {
    final src = musicSourceRegistry?.capability<ArtistContentSource>(
      widget.platform,
    );
    if (src == null || _loadingContents) return;
    setState(() {
      _loadingContents = true;
      _contentsError = '';
    });
    try {
      final page = await src.artistContents(widget.id, page: _contentPage + 1);
      if (!mounted) return;
      setState(() {
        _contentPage++;
        _contents.addAll(page.items);
        _moreContents =
            page.items.isNotEmpty &&
            (page.total == null
                ? page.items.length >= 20
                : _contents.length < page.total!);
        _loadingContents = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingContents = false;
          _contentsError = e.toString();
        });
      }
    }
  }

  /// 歌手 MV 条：有 [MvSearchSource] 能力才拉；失败静默（不挡歌曲区）。
  Future<void> _loadMvs() async {
    if (widget.platform != MusicPlatform.kugou) return;
    final src = musicSourceRegistry?.capability<MvSearchSource>(
      widget.platform,
    );
    if (src == null) return;
    setState(() => _loadingMvs = true);
    try {
      final page = await src.fetchArtistMvs(widget.id, pageSize: 12);
      if (!mounted) return;
      setState(() {
        _mvs
          ..clear()
          ..addAll(page.items);
        _loadingMvs = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMvs = false);
    }
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    final remote = await _fetchDetail();
    if (!mounted) return;
    if (remote != null) {
      setState(() {
        _artist = remote;
        _loading = false;
      });
      return;
    }
    setState(() {
      _artist = null;
      _loading = false;
      if (_error.isEmpty) {
        _error = context.l10n.geShouJiaZaiShiBaiJieKouBuKeYongHuoWuGongKaiShuJ;
      }
    });
  }

  /// 按源取歌手头部（页面只认契约，分页/字段差异收在 Source 内）。
  Future<ArtistDetail?> _fetchDetail() async {
    final source = musicSourceRegistry?.capability<ArtistDetailSource>(
      widget.platform,
    );
    if (source == null) return null;
    try {
      return await source.fetchArtistDetail(widget.id);
    } catch (e) {
      _error = e.toString();
      return null;
    }
  }

  /// 按源取歌手歌曲分页：网易 D6（offset 分页）与酷狗 page 分页由 Source 消化。
  Future<ArtistSongsPage> _fetchSongsPage(int page) async {
    final source = musicSourceRegistry?.capability<ArtistDetailSource>(
      widget.platform,
    );
    if (source == null) return const ArtistSongsPage();
    try {
      return await source.fetchArtistSongsPage(
        widget.id,
        page: page,
        pageSize: 50,
        sort: _songSort,
      );
    } catch (e) {
      _songsError = e.toString();
      return const ArtistSongsPage();
    }
  }

  Future<void> _loadSongs({bool reset = false}) async {
    final token = ++_songFetchToken;
    if (reset) {
      setState(() {
        _songs.clear();
        _songPage = 0;
        _songTotal = 0;
        _hasMore = false;
        _loadingSongs = true;
        _songsError = '';
        _loadingMore = false;
      });
    }

    final page = reset ? 1 : _songPage + 1;
    final result = await _fetchSongsPage(page);
    if (!mounted || token != _songFetchToken) return;

    if (result.songs.isEmpty && page > 1) {
      setState(() {
        _hasMore = false;
        _loadingMore = false;
      });
      return;
    }

    setState(() {
      if (reset) _songs.clear();
      _songs.addAll(result.songs);
      _songPage = page;
      _songTotal = result.total > 0
          ? result.total
          : (_artist?.songCount ?? _songs.length);
      _hasMore = result.hasMore;
      _loadingSongs = false;
      _loadingMore = false;
      if (reset && _songs.isEmpty && _songsError.isEmpty) {
        _songsError = context.l10n.zanWuGongKaiGeQu;
      }
    });

    // Background-fill remaining pages (Echo-style) so search/queue see full set.
    if (_hasMore) {
      unawaited(_loadRemaining(token));
    }
  }

  Future<void> _loadRemaining(int token) async {
    while (mounted && token == _songFetchToken && _hasMore && !_loadingMore) {
      setState(() => _loadingMore = true);
      final page = _songPage + 1;
      final result = await _fetchSongsPage(page);
      if (!mounted || token != _songFetchToken) return;
      if (result.songs.isEmpty) {
        setState(() {
          _hasMore = false;
          _loadingMore = false;
        });
        return;
      }
      setState(() {
        _songs.addAll(result.songs);
        _songPage = page;
        if (result.total > 0) _songTotal = result.total;
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    }
  }

  void _switchSort(ArtistSongSort sort) {
    if (sort == _songSort) return;
    setState(() => _songSort = sort);
    unawaited(_loadSongs(reset: true));
  }

  List<Track> get _displayedSongs {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return List.unmodifiable(_songs);
    return _songs.where((t) {
      return t.name.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  void _playAll() {
    final songs = _displayedSongs;
    if (songs.isEmpty) return;
    ref.read(playerControllerProvider.notifier).playQueue(songs, startIndex: 0);
    context.push('/player');
  }

  void _playAt(List<Track> songs, int index) {
    ref
        .read(playerControllerProvider.notifier)
        .playQueue(songs, startIndex: index);
    context.push('/player');
  }

  void _openMv(MvBrief mv) {
    if (mv.hash.isEmpty && mv.id.isEmpty) return;
    context.push(
      Uri(
        path: '/mv',
        queryParameters: {
          'id': mv.id,
          'hash': mv.hash,
          'name': mv.name,
          'artist': mv.artist,
          'cover': mv.coverUrl,
          'mixSongId': mv.mixSongId,
        },
      ).toString(),
    );
  }

  void _locateCurrent() {
    final player = ref.read(playerControllerProvider);
    final current = player.current;
    if (current == null || !_scrollController.hasClients) return;
    final displayed = _displayedSongs;
    var index = displayed.indexWhere((t) => t.id == current.id);
    if (index < 0) {
      index = _songs.indexWhere((t) => t.id == current.id);
    }
    if (index < 0) return;
    // Header (~320) + toolbar (~56) + row offset.
    final target = (index * 72.0) + 280.0;
    final max = _scrollController.position.maxScrollExtent;
    _scrollController.animateTo(
      target.clamp(0.0, max),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _showIntroDialog(String intro) {
    showDialog<void>(
      context: context,
      builder: (context) {
        final theme = OvertoneTheme.of(context);
        return AlertDialog(
          backgroundColor: theme.surface,
          title: Text(context.l10n.geShouJieShao, style: theme.section),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Text(
                intro,
                style: theme.caption.copyWith(
                  fontSize: 12,
                  height: 1.6,
                  color: theme.textSecondary,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.guanBi),
            ),
          ],
        );
      },
    );
  }

  String get _statsLine {
    final artist = _artist;
    final songCount = (artist?.songCount ?? 0) > 0
        ? artist!.songCount
        : _songs.length;
    final parts = <String>[
      context.l10n.geQu_3(songCount),
      if ((artist?.albumCount ?? 0) > 0)
        context.l10n.zhuanJi_3(artist!.albumCount),
      if ((artist?.mvCount ?? 0) > 0) '${artist!.mvCount} MV',
      context.l10n.laiYuan_3(widget.platform.label),
    ];
    return parts.join(' · ');
  }

  String get _metaLine {
    final artist = _artist;
    final parts = <String>[
      if (artist != null && artist.fansLabel.isNotEmpty)
        context.l10n.fenSi_2(artist.fansLabel),
      if (artist != null && artist.birthday.isNotEmpty) artist.birthday,
    ];
    return parts.join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final player = ref.watch(playerControllerProvider);
    final artist = _artist;
    final displayName = artist?.name ?? Uri.decodeComponent(widget.id);
    final displayed = _displayedSongs;
    final hasSongs = _songs.isNotEmpty;
    final isFiltered = _searchQuery.trim().isNotEmpty;

    return Scaffold(
      body: SmoothCustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            leading: IconButton(
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: context.l10n.fanHui,
            ),
            backgroundColor: theme.bg.withValues(alpha: 0.92),
            flexibleSpace: FlexibleSpaceBar(
              background: _ArtistHero(
                artist: artist,
                displayName: displayName,
                metaLine: _metaLine,
                statusLine: _loading
                    ? context.l10n.zaiXianJiaZai
                    : (_error.isNotEmpty ? _error : _statsLine),
                canPlay: hasSongs,
                onPlay: _playAll,
                onReload: _loadAll,
              ),
            ),
          ),
          if (int.tryParse(widget.id) != null)
            SliverToBoxAdapter(
              child: SimilarArtistsStrip(
                platform: widget.platform,
                artistId: int.tryParse(widget.id) ?? 0,
              ),
            ),
          if (artist != null && artist.intro.isNotEmpty)
            SliverToBoxAdapter(
              child: _IntroSection(
                intro: artist.intro,
                onExpand: () => _showIntroDialog(artist.intro),
              ),
            ),
          if (_mvs.isNotEmpty || _loadingMvs)
            SliverToBoxAdapter(
              child: _ArtistMvStrip(
                mvs: _mvs,
                loading: _loadingMvs,
                onOpen: _openMv,
              ),
            ),
          if (_contents.isNotEmpty ||
              _loadingContents ||
              _contentsError.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(OvertoneSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.l10n.heJiXiLie),
                    for (final p in _contents)
                      ListTile(
                        leading: const Icon(Icons.library_music_outlined),
                        title: Text(p.name),
                        subtitle: Text(
                          context.l10n.geShiPin(p.trackCount, p.platform.label),
                        ),
                        onTap: () => context.push(
                          Uri(
                            path: '/playlist/${p.id}',
                            queryParameters: {'src': p.platform.wireName},
                          ).toString(),
                          extra: p,
                        ),
                      ),
                    if (_loadingContents)
                      const Center(child: CircularProgressIndicator()),
                    if (_contentsError.isNotEmpty) Text(_contentsError),
                    if (_moreContents || _contentsError.isNotEmpty)
                      TextButton(
                        onPressed: _loadContents,
                        child: Text(context.l10n.jiaZaiGengDuoChongShi),
                      ),
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OvertoneSpacing.lg,
                OvertoneSpacing.lg,
                OvertoneSpacing.lg,
                OvertoneSpacing.sm,
              ),
              child: _SongsToolbar(
                sort: _songSort,
                onSort: _switchSort,
                searchController: _searchController,
                onSearchChanged: (v) => setState(() => _searchQuery = v),
                onLocate: _locateCurrent,
                countLabel: isFiltered
                    ? '${displayed.length} / ${_songs.length}'
                    : (_songTotal > 0 ? '$_songTotal' : '${_songs.length}'),
              ),
            ),
          ),
          if (_loadingSongs && _songs.isEmpty)
            const SliverFillRemaining(
              // SkeletonList is a ListView (a viewport), so the sliver must
              // treat it as a scrolling body or intrinsic layout asserts.
              child: SkeletonList(),
            )
          else if (_songs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AsyncBody(
                loading: false,
                hasError: true,
                isEmpty: false,
                errorMessage: _songsError.isNotEmpty
                    ? _songsError
                    : context
                          .l10n
                          .geQuJiaZaiShiBaiJieKouBuKeYongHuoWuGongKaiShuJu,
                onRetry: () => _loadSongs(reset: true),
                child: const SizedBox.shrink(),
              ),
            )
          else if (displayed.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AsyncBody(
                loading: false,
                hasError: false,
                isEmpty: true,
                emptyMessage: context.l10n.weiZhaoDaoPiPeiDeGeQu,
                onRetry: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                child: const SizedBox.shrink(),
              ),
            )
          else
            SliverList.builder(
              itemCount: displayed.length + (_hasMore || _loadingMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= displayed.length) {
                  return Padding(
                    padding: const EdgeInsets.all(OvertoneSpacing.lg),
                    child: Center(
                      child: Text(
                        _loadingMore
                            ? context.l10n.zhengZaiJiaZaiGengDuoGeQu
                            : context.l10n.shangLaHuoShaoHouJiaZaiGengDuo,
                        style: theme.caption,
                      ),
                    ),
                  );
                }
                final track = displayed[index];
                return TrackTile(
                  track: track,
                  index: index + 1,
                  showAlbum: true,
                  isPlaying: player.current?.id == track.id && player.isPlaying,
                  onTap: () => _playAt(displayed, index),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

/// 歌手 MV 横滑条：16:9 封面 + 标题 + 时长。
class _ArtistMvStrip extends StatelessWidget {
  const _ArtistMvStrip({
    required this.mvs,
    required this.loading,
    required this.onOpen,
  });

  final List<MvBrief> mvs;
  final bool loading;
  final ValueChanged<MvBrief> onOpen;

  @override
  Widget build(BuildContext context) {
    if (loading && mvs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: OvertoneSpacing.md),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (mvs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: OvertoneSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvertoneSpacing.lg,
              OvertoneSpacing.sm,
              OvertoneSpacing.lg,
              OvertoneSpacing.sm,
            ),
            child: Text('MV', style: OvertoneTheme.of(context).section),
          ),
          SizedBox(
            height: 132,
            child: OvertoneHScroll(
              builder: (context, controller, physics) => ListView.separated(
                controller: controller,
                scrollDirection: Axis.horizontal,
                physics: physics,
                padding: const EdgeInsets.symmetric(
                  horizontal: OvertoneSpacing.lg,
                ),
                itemCount: mvs.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: OvertoneSpacing.md),
                itemBuilder: (context, index) {
                  final mv = mvs[index];
                  return _MvCard(mv: mv, onTap: () => onOpen(mv));
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MvCard extends StatelessWidget {
  const _MvCard({required this.mv, required this.onTap});

  final MvBrief mv;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return SizedBox(
      width: 168,
      child: Semantics(
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoverBox(
                      seed: mv.coverUrl,
                      size: 0,
                      radius: OvertoneRadius.cover,
                    ),
                    if (mv.durationLabel.isNotEmpty)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: DurationBadge(label: mv.durationLabel),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                mv.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.caption.copyWith(color: theme.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistHero extends StatelessWidget {
  const _ArtistHero({
    required this.artist,
    required this.displayName,
    required this.metaLine,
    required this.statusLine,
    required this.canPlay,
    required this.onPlay,
    required this.onReload,
  });

  final ArtistDetail? artist;
  final String displayName;
  final String metaLine;
  final String statusLine;
  final bool canPlay;
  final VoidCallback onPlay;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    final avatarSeed = artist?.avatarUrl ?? displayName;

    return Container(
      decoration: BoxDecoration(
        gradient: archive
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [theme.primary.withValues(alpha: 0.12), theme.bg],
              ),
        color: archive ? theme.bg : null,
        border: archive
            ? Border(bottom: BorderSide(color: ArchiveChrome.lineStrong(theme)))
            : null,
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OvertoneSpacing.lg,
            56,
            OvertoneSpacing.lg,
            OvertoneSpacing.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                decoration: archive
                    ? BoxDecoration(
                        border: Border.all(
                          color: ArchiveChrome.lineStrong(theme),
                        ),
                      )
                    : null,
                child: CoverHero(
                  tag: OvertoneHeroTags.artistAvatar(artist?.id ?? displayName),
                  seed: avatarSeed,
                  size: 148,
                  radius: archive ? 0 : OvertoneRadius.card,
                  child: artist?.avatarUrl.isNotEmpty != true
                      ? Icon(
                          Icons.person_rounded,
                          size: 48,
                          color: theme.onCoverMuted,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: OvertoneSpacing.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: archive
                                ? theme.greeting.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    height: 1.1,
                                  )
                                : theme.title.copyWith(height: 1.15),
                          ),
                        ),
                        const SizedBox(width: OvertoneSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.primary),
                            borderRadius: BorderRadius.circular(
                              archive ? 0 : OvertoneRadius.tag,
                            ),
                          ),
                          child: Text(
                            'ARTIST',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: theme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      statusLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: artist == null
                            ? theme.textSecondary
                            : theme.primary,
                      ),
                    ),
                    if (metaLine.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        metaLine,
                        style: theme.caption.copyWith(
                          color: theme.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: OvertoneSpacing.lg),
                    Row(
                      children: [
                        FilledButton.icon(
                          onPressed: canPlay ? onPlay : null,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(context.l10n.boFangReMen),
                        ),
                        const SizedBox(width: OvertoneSpacing.sm),
                        TextButton(
                          onPressed: onReload,
                          child: Text(context.l10n.chongXinJiaZai),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IntroSection extends StatelessWidget {
  const _IntroSection({required this.intro, required this.onExpand});

  final String intro;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvertoneSpacing.lg,
        OvertoneSpacing.md,
        OvertoneSpacing.lg,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.geShouJieShao,
            style: theme.section.copyWith(fontSize: 15),
          ),
          const SizedBox(height: OvertoneSpacing.sm),
          Text(
            intro,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.caption.copyWith(height: 1.5),
          ),
          TextButton(
            onPressed: onExpand,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 0),
              minimumSize: const Size(0, 28),
            ),
            child: Text(
              context.l10n.chaKanXiangQing,
              style: theme.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SongsToolbar extends StatelessWidget {
  const _SongsToolbar({
    required this.sort,
    required this.onSort,
    required this.searchController,
    required this.onSearchChanged,
    required this.onLocate,
    required this.countLabel,
  });

  final ArtistSongSort sort;
  final ValueChanged<ArtistSongSort> onSort;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onLocate;
  final String countLabel;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.l10n.geQu, style: theme.section),
        const SizedBox(width: OvertoneSpacing.sm),
        Flexible(child: Text(countLabel, style: theme.caption)),
      ],
    );
    final sortControl = SegmentedButton<ArtistSongSort>(
      segments: [
        ButtonSegment(
          value: ArtistSongSort.hot,
          label: Text(context.l10n.reMen),
        ),
        ButtonSegment(
          value: ArtistSongSort.newest,
          label: Text(context.l10n.zuiXin),
        ),
      ],
      selected: {sort},
      onSelectionChanged: (s) => onSort(s.first),
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
    final searchField = SizedBox(
      height: 36,
      child: TextField(
        controller: searchController,
        onChanged: onSearchChanged,
        style: theme.caption.copyWith(color: theme.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          hintText: context.l10n.souSuoGeQu,
          hintStyle: theme.caption,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: theme.textTertiary,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          filled: true,
          fillColor: theme.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(
              archive ? 0 : OvertoneRadius.tile,
            ),
            borderSide: BorderSide(
              color: archive ? ArchiveChrome.lineStrong(theme) : theme.divider,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(
              archive ? 0 : OvertoneRadius.tile,
            ),
            borderSide: BorderSide(
              color: archive ? ArchiveChrome.lineStrong(theme) : theme.divider,
            ),
          ),
        ),
      ),
    );
    final locateButton = IconButton(
      onPressed: onLocate,
      tooltip: context.l10n.dingWeiDangQianBoFang,
      icon: const Icon(Icons.my_location_rounded, size: 20),
      color: theme.textSecondary,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // 三个控件挤一行约需 450px：360dp 屏 / 系统大字号下必然 RenderFlex
        // overflow。宽度不够就把「标题+排序」和「搜索+定位」拆成两行，
        // 而不是让整排溢出出黄黑条。
        final compact = constraints.maxWidth < 520;
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [heading, const Spacer(), sortControl]),
              const SizedBox(height: OvertoneSpacing.sm),
              Row(
                children: [
                  Expanded(child: searchField),
                  locateButton,
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            heading,
            const Spacer(),
            sortControl,
            const SizedBox(width: OvertoneSpacing.sm),
            // 之前写死 180 宽：窄屏撑破、宽屏又太挤。改成有上下限的弹性宽度，
            // 空间不足时优先让搜索框变窄而不是溢出。
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, maxWidth: 220),
                child: searchField,
              ),
            ),
            const SizedBox(width: OvertoneSpacing.xs),
            locateButton,
          ],
        );
      },
    );
  }
}
