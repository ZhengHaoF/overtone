import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/track.dart';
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
import 'package:overtone/l10n/l10n.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  List<HistoryEntry> _entries = const [];
  bool _loading = true;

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
      if (!mounted) return;
      setState(() {
        _entries = entries;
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
        title: _isSearching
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
          if (_entries.isNotEmpty) ...[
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
          : _buildRecordsTab(theme, player, filteredTracks),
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
}

