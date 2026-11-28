import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/track.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../data/storage/overtone_db.dart';
import '../../data/storage/queue_store.dart';
import '../../features/player/player_controller.dart';
import '../../shared/widgets/archive_chrome.dart';
import '../../shared/widgets/async_body.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/removable_row.dart';
import '../../shared/widgets/smooth_scroll.dart';
import 'history_stats.dart';
import 'history_visuals.dart';
import 'package:overtone/l10n/l10n.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  List<HistoryEntry> _entries = const [];
  bool _loading = true;

  /// 终身实听毫秒（[QueueStore.loadListenTotalMs]；不随历史裁剪/清空归零）。
  int _listenedTotalMs = 0;
  int _selectedTab = 0; // 0: 播放记录, 1: 听歌统计

  // Search in records
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    // 页面走人但 SnackBar 还没走完的删除：补落库，别悄悄丢掉。
    for (final id in _pendingDeletes.keys.toList()) {
      unawaited(_commitDelete(id));
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final store = await QueueStore.open();
      final entries = await store.loadHistoryEntriesAsync();
      final listenedTotalMs = await store.loadListenTotalMs();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _listenedTotalMs = listenedTotalMs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _entries = const [];
        _loading = false;
      });
    }
  }

  /// 待真正落库的删除：SnackBar 还在时只从内存里摘掉，撤销直接放回原位，
  /// 只有 SnackBar 走完了才去删库——省一条「按原 playedAt 回写」的写口。
  final Map<String, ({int index, HistoryEntry entry})> _pendingDeletes = {};
  final Set<String> _committedDeletes = {};

  /// [animate] 为 false 时只做事、不弹 SnackBar——滑删（Dismissible）和
  /// RemovableRow 各自负责动画与提示，这里就不再重复弹一次。
  Future<void> _deleteItem(String trackId, {bool animate = true}) async {
    final index = _entries.indexWhere((e) => e.track.identityKey == trackId);
    if (index < 0) return;
    final entry = _entries[index];
    if (!mounted) return;
    setState(() {
      _entries = _entries.where((e) => e.track.identityKey != trackId).toList();
      _pendingDeletes[trackId] = (index: index, entry: entry);
    });
    if (!animate) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final closed = messenger
        .showSnackBar(
          SnackBar(
            content:  Text(context.l10n.yiCongBoFangLiShiZhongYiChu),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: context.l10n.cheXiao,
              onPressed: () => _undoDelete(trackId),
            ),
          ),
        )
        .closed;
    unawaited(
      closed.then((reason) {
        if (reason == SnackBarClosedReason.action) return;
        unawaited(_commitDelete(trackId));
      }),
    );
  }

  Future<void> _undoDelete(String trackId) async {
    final pending = _pendingDeletes.remove(trackId);
    if (pending == null || !mounted) return;
    setState(() {
      final next = List<HistoryEntry>.of(_entries);
      // clamp 返回 num，这里要 int；原索引可能被后来的删除挤到越界。
      final at = pending.index > next.length ? next.length : pending.index;
      next.insert(at, pending.entry);
      _entries = next;
    });
  }

  Future<void> _commitDelete(String trackId) async {
    final pending = _pendingDeletes.remove(trackId);
    if (pending == null) return;
    if (!_committedDeletes.add(trackId)) return;
    try {
      final store = await QueueStore.open();
      await store.deleteHistory(
        pending.entry.track.id,
        platform: pending.entry.track.platform,
      );
    } catch (_) {}
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await confirmOvertoneAction(
      context,
      title: context.l10n.qingKongBoFangLiShi,
      message: context.l10n.queDingYaoQingKongQuanBuBoFangLiShiMaCiCaoZuoWuF,
      confirmLabel: context.l10n.qingKong,
      danger: true,
    );

    if (confirmed) {
      try {
        final store = await QueueStore.open();
        await store.clearHistory();
        if (!mounted) return;
        setState(() {
          _entries = const [];
          _isSearching = false;
          _searchController.clear();
          _searchQuery = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(
            content: Text(context.l10n.boFangLiShiYiQingKong),
            duration: Duration(seconds: 2),
          ),
        );
      } catch (_) {}
    }
  }

  List<Track> _getFilteredTracks() {
    final tracks = _entries.map((e) => e.track).toList();
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks.where((t) {
      return t.name.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final player = ref.watch(playerControllerProvider);
    final filteredTracks = _getFilteredTracks();

    return ArchivePageScaffold(
      appBar: AppBar(
        title: _isSearching && _selectedTab == 0
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: theme.body,
                decoration: InputDecoration(
                  hintText: context.l10n.souSuoLiShiGeQuGeShou,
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
            :  Text(context.l10n.boFangLiShi),
        actions: [
          if (_selectedTab == 0 && _entries.isNotEmpty) ...[
            IconButton(
              icon: Icon(
                _isSearching ? Icons.close_rounded : Icons.search_rounded,
              ),
              tooltip: _isSearching
                ? context.l10n.guanBiSouSuo
                : context.l10n.souSuoLiShi,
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
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: context.l10n.qingKongLiShi,
              onPressed: _confirmClearHistory,
            ),
          ],
        ],
      ),
      // 满宽：与「我的」/「个人中心」同宽（原 DesktopContentConstraint.list
      // 把内容限到 960 居中，比个人中心两侧各多出 ~42px 空白，视觉上没对齐）。
      body: _loading
          ? const SkeletonList()
          : Column(
              children: [
                // Tab selector
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvertoneSpacing.lg,
                    vertical: OvertoneSpacing.xs,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      segments:  [
                        ButtonSegment(
                          value: 0,
                          label: Text(context.l10n.boFangJiLu),
                          icon: Icon(Icons.history_rounded, size: 20),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text(context.l10n.tingGeTongJi),
                          icon: Icon(Icons.bar_chart_rounded, size: 20),
                        ),
                      ],
                      selected: {_selectedTab},
                      onSelectionChanged: (val) {
                        setState(() {
                          _selectedTab = val.first;
                          if (_selectedTab != 0 && _isSearching) {
                            _isSearching = false;
                            _searchController.clear();
                            _searchQuery = '';
                          }
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: OvertoneSpacing.xs),
                Expanded(
                  child: _selectedTab == 0
                      ? _buildRecordsTab(theme, player, filteredTracks)
                      : _buildStatsTab(theme),
                ),
              ],
            ),
    );
  }

  Widget _buildRecordsTab(
    OvertoneTheme theme,
    PlayerState player,
    List<Track> filteredTracks,
  ) {
    if (_entries.isEmpty) {
      return AsyncBody(
        loading: false,
        hasError: false,
        isEmpty: true,
        emptyMessage: context.l10n.haiMeiYouBoFangJiLuQuSouSuoTingYiShouBa,
        onRetry: _load,
        child: const SizedBox.shrink(),
      );
    }

    if (filteredTracks.isEmpty) {
      return AsyncBody(
        loading: false,
        hasError: false,
        isEmpty: true,
        emptyMessage: context.l10n.weiZhaoDaoPiPeiDeBoFangJiLu,
        onRetry: () {
          _searchController.clear();
          setState(() => _searchQuery = '');
        },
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
                    ? context.l10n.zhaoDaoShouGongShou(filteredTracks.length, _entries.length)
                    : context.l10n.gongShou_2(filteredTracks.length),
                style: theme.caption,
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () {
                  ref
                      .read(playerControllerProvider.notifier)
                      .playQueue(filteredTracks, startIndex: 0);
                  context.push('/player');
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label:  Text(context.l10n.boFangQuanBu),
              ),
            ],
          ),
        ),
        Expanded(
          child: SmoothListViewBuilder(
            itemCount: filteredTracks.length,
            itemBuilder: (context, index) {
              final track = filteredTracks[index];
              return Dismissible(
                key: Key('history_${track.identityKey}_$index'),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: theme.danger.withValues(alpha: 0.8),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete_rounded, color: Colors.white),
                ),
                onDismissed: (_) =>
                    _deleteItem(track.identityKey, animate: false),
                child: RemovableRow(
                  message: context.l10n.yiCongBoFangLiShiZhongYiChu,
                  // 只动内存：撤销要能按原位置放回去。
                  onRemove: () =>
                      _deleteItem(track.identityKey, animate: false),
                  onUndo: () => _undoDelete(track.identityKey),
                  onCommit: () => _commitDelete(track.identityKey),
                  builder: (context, requestRemove) => TrackTile(
                    track: track,
                    // 历史是跨源混排的，标明每首来自哪个音源。
                    showSource: true,
                    isPlaying:
                        player.current?.identityKey == track.identityKey &&
                        player.isPlaying,
                    trailing: IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: theme.textSecondary.withValues(alpha: 0.6),
                      ),
                      tooltip: context.l10n.congLiShiYiChu,
                      onPressed: requestRemove,
                    ),
                    onArtistTap: artistTapFor(context, track),
                    onTap: () {
                      ref
                          .read(playerControllerProvider.notifier)
                          .playQueue(filteredTracks, startIndex: index);
                      context.push('/player');
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// 上次播放日期（数字格式，供最常播放列表用）。
  String _lastPlayedLabel(int playedAt) {
    final d = DateTime.fromMillisecondsSinceEpoch(playedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}.${two(d.month)}.${two(d.day)}';
  }

  Widget _buildStatsTab(OvertoneTheme theme) {
    if (_entries.isEmpty) {
      return AsyncBody(
        loading: false,
        hasError: false,
        isEmpty: true,
        emptyMessage: context.l10n.zanWuTingGeShuJuTingJiShouGeHouZaiLaiKanKanFenXi,
        onRetry: _load,
        child: const SizedBox.shrink(),
      );
    }

    // 统计聚合走 history_stats（口径对齐 EchoMusic）：已记录时长来自终身聚合
    // （不随历史裁剪/清空归零），次数 / 歌手 / 足迹全部按 playCount 加权。
    final stats = buildHistoryStats(
      _entries,
      listenedTotalMs: _listenedTotalMs,
    );
    final totalSongs = stats.totalSongs;
    final totalMinutes = (stats.listenedMs / 60000).round();
    final durationText = totalMinutes < 60
        ? context.l10n.fenZhong(totalMinutes)
        : totalMinutes < 6000
            ? context.l10n.xiaoShi((totalMinutes / 60).toStringAsFixed(1))
            : context.l10n.tianShi((totalMinutes / 1440).toStringAsFixed(1));

    // 足迹窗口标签：「MM.dd — MM.dd」（窗首 → 今天，对齐 EchoMusic calendarLabel）。
    String two(int v) => v.toString().padLeft(2, '0');
    final rangeLabel =
        '${two(stats.calendarStart.month)}.${two(stats.calendarStart.day)} — '
        '${two(DateTime.now().month)}.${two(DateTime.now().day)}';

    // 3. Top artists（plays 加权；同分按 songs→名称码点序，见 history_stats）
    final topArtistsList = stats.topArtists.take(5).toList();

    return SmoothListView(
      padding: const EdgeInsets.fromLTRB(
        OvertoneSpacing.lg,
        OvertoneSpacing.md,
        OvertoneSpacing.lg,
        OvertoneSpacing.xxl,
      ),
      children: [
        // Metric Cards（对齐 EchoMusic 四卡：歌曲数 / 已记录时长 / 常听歌手 / 复听占比）
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.music_note_rounded,
                color: theme.primary,
                label: context.l10n.liShiQuMu,
                value: context.l10n.shou_2(totalSongs),
              ),
            ),
            const SizedBox(width: OvertoneSpacing.md),
            Expanded(
              child: _MetricCard(
                icon: Icons.access_time_rounded,
                // 原来是写死的 0xFF5B7CFF（深色主题的 primary），浅色下是一块
                // 深蓝压在浅底卡片上；这里跟着当前调色板走。
                color: theme.primary,
                label: context.l10n.yiJiLuShiChang,
                value: durationText,
              ),
            ),
          ],
        ),
        const SizedBox(height: OvertoneSpacing.md),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.person_pin_rounded,
                color: theme.primary,
                label: context.l10n.changTingGeShou,
                value: context.l10n.wei(stats.artistCount),
              ),
            ),
            const SizedBox(width: OvertoneSpacing.md),
            Expanded(
              child: _MetricCard(
                icon: Icons.repeat_rounded,
                color: theme.primary,
                label: context.l10n.fuTingGeQuZhanBi,
                value: '${stats.replayPercent}%',
              ),
            ),
          ],
        ),
        const SizedBox(height: OvertoneSpacing.lg),

        // 35 天足迹热力日历（对齐 EchoMusic calendar-panel：周对齐 5×7，
        // 混色 0.18+0.72×ratio，今天描边、未来置灰、四档图例）。
        GlassSurface(
          padding: const EdgeInsets.all(OvertoneSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 16,
                    color: theme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.tingGeZuJi,
                      style: theme.section.copyWith(fontSize: 15),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    context.l10n.zuJiShu(stats.calendarSongs),
                    style: theme.caption,
                  ),
                ],
              ),
              const SizedBox(height: OvertoneSpacing.xs),
              Text(
                '$rangeLabel · ${context.l10n.meiShouGeZuiHouChuXianDeRiQi}',
                style: theme.caption.copyWith(fontSize: 10),
              ),
              const SizedBox(height: OvertoneSpacing.md),
              // 周头：一…日（calendarStart 恒为周一，列序对齐 EchoMusic）。
              Row(
                children: [
                  for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.caption.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // 5 行 7 列；格子 1:1（对齐 EchoMusic calendar-day 高 35）。
              for (var row = 0; row < 5; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      for (final day in stats.calendarDays.skip(row * 7).take(7))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: Container(
                                // 混色：surfaceElevated 向主色按 0.18+0.72×ratio 靠；
                                // 空日用文字色 3.5% 灰底（对齐 EchoMusic dayBackground）。
                                decoration: BoxDecoration(
                                  color: day.count > 0
                                      ? Color.lerp(
                                          theme.surfaceElevated,
                                          theme.primary,
                                          0.18 + 0.72 * day.ratio,
                                        )
                                      : theme.textSecondary.withValues(alpha: 0.035),
                                  borderRadius: BorderRadius.circular(OvertoneRadius.small),
                                  border: day.isToday
                                      ? Border.fromBorderSide(
                                          BorderSide(
                                            color: theme.primary,
                                            width: 1,
                                          ),
                                        )
                                      : null,
                                ),
                                child: Center(
                                  child: Opacity(
                                    opacity: day.isFuture ? 0.25 : 1,
                                    child: Text(
                                      '${day.day}',
                                      style: theme.caption.copyWith(
                                        fontSize: 10,
                                        fontWeight: day.isToday
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        // 热格子反白（对齐 is-peak）。
                                        color: day.ratio > 0.6
                                            ? theme.onAccent
                                            : theme.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              // 图例：颜色越深 = 足迹越多（四档 .12/.37/.62/.87）。
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.yanSeYueShenZuoJiYueDuo,
                      style: theme.caption.copyWith(fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            theme.surfaceElevated,
                            theme.primary,
                            0.12 + i * 0.25,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: OvertoneSpacing.lg),

        // 24 小时音乐时钟（对齐 EchoMusic clock-panel：24 辐条由内向外按
        // 0.16+0.84×ratio 生长，中心峰值时刻，四方位刻度 00/06/12/18）。
        GlassSurface(
          padding: const EdgeInsets.all(OvertoneSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.wb_twilight_rounded,
                    size: 16,
                    color: theme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.yinYueShiZhong,
                    style: theme.section.copyWith(fontSize: 15),
                  ),
                ],
              ),
              const SizedBox(height: OvertoneSpacing.md),
              Center(
                child: MusicClockWidget(
                  hourCounts24: stats.hourCounts24,
                  peakLabel: stats.peakHour >= 0
                      ? '${two(stats.peakHour)}:00'
                      : '—',
                  caption: context.l10n.zuiMiJiDeShiKe,
                  primary: theme.primary,
                  muted: theme.textSecondary,
                  captionColor: theme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvertoneSpacing.lg),

        // 最常听专辑黑胶（对齐 EchoMusic album-card：唱片 + 封面叠放、
        // 名称 + 「N 首歌，N 次回访」）。
        if (stats.topAlbum != null) ...[
          const SizedBox(height: OvertoneSpacing.lg),
          GlassSurface(
            padding: const EdgeInsets.all(OvertoneSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.zuiChangTingZhuanJi,
                  style: theme.caption.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: OvertoneSpacing.md),
                VinylScene(
                  cover: stats.topAlbum!.cover,
                  primary: theme.primary,
                ),
                const SizedBox(height: OvertoneSpacing.md),
                Text(
                  stats.topAlbum!.name,
                  style: theme.body.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: OvertoneSpacing.xs),
                Text(
                  context.l10n.geShuCihuiFang(
                    stats.topAlbum!.songs,
                    stats.topAlbum!.plays,
                  ),
                  style: theme.caption,
                ),
              ],
            ),
          ),
        ],

        // Top Artists
        if (topArtistsList.isNotEmpty)
          GlassSurface(
            padding: const EdgeInsets.all(OvertoneSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_pin_rounded,
                      size: 16,
                      color: theme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.changTingGeShouTopBang,
                      style: theme.section.copyWith(fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: OvertoneSpacing.md),
                for (int i = 0; i < topArtistsList.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == 0
                                ? const Color(0xFFFFD700).withValues(alpha: 0.2)
                                : i == 1
                                ? const Color(0xFFC0C0C0).withValues(alpha: 0.2)
                                : i == 2
                                ? const Color(0xFFCD7F32).withValues(alpha: 0.2)
                                : theme.surfaceElevated,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: i == 0
                                  ? OvertoneBrandColor.rankGold
                                  : i == 1
                                  ? OvertoneBrandColor.rankSilver
                                  : i == 2
                                  ? OvertoneBrandColor.rankBronze
                                  : theme.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: OvertoneSpacing.md),
                        Expanded(
                          child: Text(
                            topArtistsList[i].name,
                            style: theme.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          context.l10n.ci(topArtistsList[i].plays),
                          style: theme.caption,
                        ),
                      ],
                    ),
                  ),
                  if (i < topArtistsList.length - 1)
                    Divider(
                      height: 1,
                      color: theme.divider.withValues(alpha: 0.3),
                    ),
                ],
              ],
            ),
          ),

        // Top Songs — 最常播放（playCount 加权 + 上次播放日期）
        if (stats.topSongs.isNotEmpty) ...[
          const SizedBox(height: OvertoneSpacing.lg),
          GlassSurface(
            padding: const EdgeInsets.all(OvertoneSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                      color: theme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.zuiChangBoFang,
                      style: theme.section.copyWith(fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: OvertoneSpacing.md),
                for (int i = 0; i < stats.topSongs.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == 0
                                ? const Color(0xFFFFD700).withValues(alpha: 0.2)
                                : i == 1
                                    ? const Color(0xFFC0C0C0).withValues(alpha: 0.2)
                                    : i == 2
                                        ? const Color(0xFFCD7F32).withValues(alpha: 0.2)
                                        : theme.surfaceElevated,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: i == 0
                                  ? OvertoneBrandColor.rankGold
                                  : i == 1
                                      ? OvertoneBrandColor.rankSilver
                                      : i == 2
                                          ? OvertoneBrandColor.rankBronze
                                          : theme.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: OvertoneSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stats.topSongs[i].entry.track.name,
                                style: theme.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                stats.topSongs[i].entry.track.artist,
                                style: theme.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: OvertoneSpacing.md),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              context.l10n.ci(stats.topSongs[i].plays),
                              style: theme.caption,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _lastPlayedLabel(stats.topSongs[i].lastPlayedAt),
                              style: theme.caption.copyWith(
                                color: theme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (i < stats.topSongs.length - 1)
                    Divider(
                      height: 1,
                      color: theme.divider.withValues(alpha: 0.3),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    return GlassSurface(
      padding: const EdgeInsets.all(OvertoneSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(
                    archive ? 0 : OvertoneRadius.tag,
                  ),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 8),
              Text(label, style: theme.caption),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: theme.title.copyWith(fontSize: 18),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

