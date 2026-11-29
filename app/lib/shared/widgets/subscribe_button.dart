import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/registry.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import 'package:overtone/l10n/l10n.dart';

/// 资源订阅（歌单 / 专辑 / 歌手）的三态按钮。
///
/// 只认能力：`registry.capability<ResourceSubscriptionSource>(platform)` 为
/// null 时**整块不渲染**（酷狗暂无订阅写口），不做「支持/不支持」文案分支。
///
/// 服务端没有提供「当前是否已收藏」的读口，故本地从「未收藏」起算、点一次
/// 翻转一次并乐观更新；失败回滚并 toast。
class SubscribeButton extends ConsumerStatefulWidget {
  const SubscribeButton({
    super.key,
    required this.platform,
    this.playlistId,
    this.albumId,
    this.artistId,
  }) : assert(
         playlistId != null || albumId != null || artistId != null,
         '至少给一个资源 id',
       );

  final MusicPlatform platform;
  final String? playlistId;
  final String? albumId;
  final String? artistId;

  @override
  ConsumerState<SubscribeButton> createState() => _SubscribeButtonState();
}

class _SubscribeButtonState extends ConsumerState<SubscribeButton> {
  bool _subscribed = false;
  bool _busy = false;

  ResourceSubscriptionSource? get _source =>
      musicSourceRegistry?.capability<ResourceSubscriptionSource>(
        widget.platform,
      );

  Future<void> _toggle() async {
    final source = _source;
    if (source == null || _busy) return;
    final target = !_subscribed;
    setState(() {
      _busy = true;
      _subscribed = target;
    });
    try {
      if (widget.playlistId != null) {
        final id = int.tryParse(widget.playlistId!);
        if (id == null) return;
        await source.setPlaylistSubscribed(id, subscribed: target);
      } else if (widget.albumId != null) {
        final id = int.tryParse(widget.albumId!);
        if (id == null) return;
        await source.setAlbumSubscribed(id, subscribed: target);
      } else {
        final id = int.tryParse(widget.artistId!);
        if (id == null) return;
        await source.setArtistSubscribed(id, subscribed: target);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _subscribed = !target);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_source == null) return const SizedBox.shrink();
    return IconButton(
      onPressed: _busy ? null : _toggle,
      icon: Icon(
        _subscribed
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
      ),
      tooltip: _subscribed ? context.l10n.yiQuXiaoShouCang : context.l10n.shouCang,
    );
  }
}

/// 相似歌手：横向卡片条；无 [SimilarSource] 能力或拉不到结果时整块不渲染。
class SimilarArtistsStrip extends ConsumerStatefulWidget {
  const SimilarArtistsStrip({
    super.key,
    required this.platform,
    required this.artistId,
  });

  final MusicPlatform platform;
  final int artistId;

  @override
  ConsumerState<SimilarArtistsStrip> createState() =>
      _SimilarArtistsStripState();
}

class _SimilarArtistsStripState extends ConsumerState<SimilarArtistsStrip> {
  List<({String id, String name, String avatarUrl})> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final source = musicSourceRegistry?.capability<SimilarSource>(
      widget.platform,
    );
    if (source == null) return;
    final artists = await source.similarArtists(widget.artistId);
    if (!mounted) return;
    setState(() {
      _items = [
        for (final a in artists.take(12))
          (id: a.id, name: a.name, avatarUrl: a.avatarUrl),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final theme = OvertoneTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvertoneSpacing.lg,
        OvertoneSpacing.md,
        OvertoneSpacing.lg,
        OvertoneSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.xiangSiGeShou, style: theme.section),
          const SizedBox(height: OvertoneSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _items)
                ActionChip(
                  avatar: const Icon(Icons.person_outline_rounded, size: 16),
                  label: Text(
                    a.name,
                    style: theme.caption,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () => context.push('/artist/${a.id}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}