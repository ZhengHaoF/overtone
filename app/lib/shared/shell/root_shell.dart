import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:overtone/l10n/l10n.dart';
import 'package:window_manager/window_manager.dart' show windowManager;

import '../../core/theme/archive_skin.dart';
import '../../core/theme/glass_tokens.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../core/theme/responsive.dart';
import '../../features/player/player_controller.dart';
import '../../shared/widgets/desktop_player_bar.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/magi_chrome.dart';
import '../../shared/widgets/mini_player_bar.dart';
import '../widgets/archive_skin_scope.dart';
import 'desktop_sidebar.dart';
import 'desktop_title_bar.dart';

class _TogglePlayIntent extends Intent {
  const _TogglePlayIntent();
}

class _SeekForwardIntent extends Intent {
  const _SeekForwardIntent();
}

class _SeekBackwardIntent extends Intent {
  const _SeekBackwardIntent();
}

class _NextTrackIntent extends Intent {
  const _NextTrackIntent();
}

class _PrevTrackIntent extends Intent {
  const _PrevTrackIntent();
}

class _OpenSearchIntent extends Intent {
  const _OpenSearchIntent();
}

class _CloseOrBackIntent extends Intent {
  const _CloseOrBackIntent();
}

class _NextTabIntent extends Intent {
  const _NextTabIntent();
}

class _PrevTabIntent extends Intent {
  const _PrevTabIntent();
}

/// Bottom tabs with macOS Dock-style icon magnify/bounce and a light
/// Spaces-like content transition. Router (IndexedStack) is untouched.
/// On desktop wide screens (>= 800px), automatically switches to DesktopShell.
class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell>
    with TickerProviderStateMixin {
  late final AnimationController _bounce;
  late final AnimationController _navFade;
  int _prevIndex = 0;
  int _navOrder = 0;
  double _navDirection = 1;

  static List<(IconData, IconData, String)> get _tabs => [
    (Icons.explore_outlined, Icons.explore_rounded, l10n.faXian),
    (Icons.person_outline_rounded, Icons.person_rounded, l10n.woDe),
  ];

  int _indexOf(String location) => switch (location) {
    _
        when location.startsWith('/profile') ||
            location.startsWith('/history') ||
            location.startsWith('/likes') ||
            location.startsWith('/cloud') ||
            location.startsWith('/settings') =>
      1,
    _ => 0,
  };

  /// Sidebar reading order — used for content drift direction.
  static int _sidebarOrder(String location) => switch (true) {
    _ when location.startsWith('/discovery') => 1,
    _ when location.startsWith('/daily') => 2,
    _ when location.startsWith('/ranks') || location.startsWith('/rank/') => 3,
    _ when location.startsWith('/fm') => 4,
    _ when location.startsWith('/profile') => 5,
    _ when location.startsWith('/likes') => 6,
    _ when location.startsWith('/cloud') => 7,
    _ when location.startsWith('/history') => 8,
    _ when location.startsWith('/search') => 9,
    _ when location.startsWith('/settings') => 10,
    _ => 0,
  };

  @override
  void initState() {
    super.initState();
    _prevIndex = _indexOf(widget.location);
    _navOrder = _sidebarOrder(widget.location);
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _navFade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant RootShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _indexOf(widget.location);
    if (next != _indexOf(oldWidget.location)) {
      _prevIndex = _indexOf(oldWidget.location);
      _bounce.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _bounce.dispose();
    _navFade.dispose();
    super.dispose();
  }

  void _goTo(int index, String path) {
    if (_indexOf(widget.location) == index) return;
    _prevIndex = _indexOf(widget.location);
    _bounce.forward(from: 0);
    context.go(path);
  }

  /// Desktop sidebar switch: swap the pane, then fade/drift it in.
  ///
  /// `context.go` replaces the shell branch stack (and flips IndexedStack
  /// across branches) without a [PageRoute] transition — animating here is
  /// what the user sees when clicking the rail.
  void _desktopNavigate(String path) {
    if (!mounted || path == widget.location) return;
    final nextOrder = _sidebarOrder(path);
    _navDirection = nextOrder >= _navOrder ? 1.0 : -1.0;
    _navOrder = nextOrder;
    context.go(path);
    _navFade.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild dock/scaffold colors when MaterialApp theme flips.
    final theme = OvertoneTheme.of(context);
    final isDesktop = isDesktopView(context);
    final skin = ArchiveSkinActive.skinOf(context);
    final magi = skin.isEva;

    if (isDesktop) {
      final desktopBody = Column(
        children: [
          DesktopTitleBar(
            onClose: () async {
              // 与托盘关闭同一链路：拦原生 close，交给 shell 决定。
              await windowManager.close();
            },
          ),
          Expanded(
            child: Row(
              children: [
                DesktopSidebar(
                  location: widget.location,
                  onNavigate: _desktopNavigate,
                ),
                Expanded(
                  child: _DesktopNavTransition(
                    animation: _navFade,
                    direction: _navDirection,
                    child: widget.child,
                  ),
                ),
              ],
            ),
          ),
          const DesktopPlayerBar(),
        ],
      );
      return Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.space): _TogglePlayIntent(),
          SingleActivator(LogicalKeyboardKey.arrowRight): _SeekForwardIntent(),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _SeekBackwardIntent(),
          // J/K 上下首（vim 习惯）；N/P 兜底。
          SingleActivator(LogicalKeyboardKey.keyJ): _NextTrackIntent(),
          SingleActivator(LogicalKeyboardKey.keyK): _PrevTrackIntent(),
          SingleActivator(LogicalKeyboardKey.keyN): _NextTrackIntent(),
          SingleActivator(LogicalKeyboardKey.keyP): _PrevTrackIntent(),
          // / 或 Ctrl+F 聚焦搜索。
          SingleActivator(LogicalKeyboardKey.slash): _OpenSearchIntent(),
          SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _OpenSearchIntent(),
          SingleActivator(LogicalKeyboardKey.escape): _CloseOrBackIntent(),
          // Ctrl+←/→ 切主 tab。
          SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
              _NextTabIntent(),
          SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
              _PrevTabIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _TogglePlayIntent: CallbackAction<_TogglePlayIntent>(
              onInvoke: (_) {
                ref.read(playerControllerProvider.notifier).togglePlay();
                return null;
              },
            ),
            _SeekForwardIntent: CallbackAction<_SeekForwardIntent>(
              onInvoke: (_) {
                ref.read(playerControllerProvider.notifier).seekBy(5000);
                return null;
              },
            ),
            _SeekBackwardIntent: CallbackAction<_SeekBackwardIntent>(
              onInvoke: (_) {
                ref.read(playerControllerProvider.notifier).seekBy(-5000);
                return null;
              },
            ),
            _NextTrackIntent: CallbackAction<_NextTrackIntent>(
              onInvoke: (_) {
                unawaited(ref.read(playerControllerProvider.notifier).next());
                return null;
              },
            ),
            _PrevTrackIntent: CallbackAction<_PrevTrackIntent>(
              onInvoke: (_) {
                unawaited(
                  ref.read(playerControllerProvider.notifier).previous(),
                );
                return null;
              },
            ),
            _OpenSearchIntent: CallbackAction<_OpenSearchIntent>(
              onInvoke: (_) {
                if (!widget.location.startsWith('/search')) {
                  context.push('/search');
                }
                return null;
              },
            ),
            _CloseOrBackIntent: CallbackAction<_CloseOrBackIntent>(
              onInvoke: (_) {
                // 弹层/路由能 pop 就 pop；否则退回上一个主 tab 入口。
                if (context.canPop()) {
                  context.pop();
                } else if (widget.location.startsWith('/search') ||
                    widget.location.startsWith('/discovery') ||
                    widget.location.startsWith('/daily') ||
                    widget.location.startsWith('/ranks') ||
                    widget.location.startsWith('/rank/') ||
                    widget.location.startsWith('/fm')) {
                  context.go('/explore');
                } else if (widget.location.startsWith('/likes') ||
                    widget.location.startsWith('/cloud') ||
                    widget.location.startsWith('/history') ||
                    widget.location.startsWith('/settings') ||
                    widget.location.startsWith('/profile/detail')) {
                  context.go('/profile');
                }
                return null;
              },
            ),
            _NextTabIntent: CallbackAction<_NextTabIntent>(
              onInvoke: (_) {
                final next = _indexOf(widget.location) == 0
                    ? '/profile'
                    : '/explore';
                if (widget.location != next) _desktopNavigate(next);
                return null;
              },
            ),
            _PrevTabIntent: CallbackAction<_PrevTabIntent>(
              onInvoke: (_) {
                final prev = _indexOf(widget.location) == 0
                    ? '/profile'
                    : '/explore';
                if (widget.location != prev) _desktopNavigate(prev);
                return null;
              },
            ),
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: magi ? Colors.transparent : theme.bg,
              body: _MagiShellBody(
                enabled: magi,
                child: ArchiveSkinActive.skinOf(context).isGlass
                    ? GlassAmbientBackdrop(child: desktopBody)
                    : desktopBody,
              ),
            ),
          ),
        ),
      );
    }

    // 全屏路由（/player、/player/lyrics、/login、/netease-login）挂在 shell
    // 之外，压根不会渲染本组件；能走进来的都是两个主 branch 内的路径。
    //
    // 所以**不再按路由字面值判断**要不要播放条：二级页（歌单/专辑/歌手/榜单/
    // 历史/我喜欢/设置/个人中心/搜索…）同样要挂 MiniPlayerBar，否则在详情页
    // 起一首歌再返回，底部既看不到在播什么、也没有回播放器的入口。
    // 只有底部 Tab 栏是主 tab 专属——深页带 tab 会把层级关系画错。
    final isMainTab =
        widget.location == '/explore' || widget.location == '/profile';

    final index = _indexOf(widget.location);
    // easeOutBack — light Dock bounce without looking springy-cheap.
    final bounceT = CurvedAnimation(parent: _bounce, curve: Curves.easeOutBack);

    final dockBar = _DockNavBar(
      index: index,
      bounce: bounceT,
      tabs: _tabs,
      onTap: (i) {
        switch (i) {
          case 0:
            _goTo(0, '/explore');
          case 1:
            _goTo(1, '/profile');
        }
      },
    );
    final miniBar = MiniPlayerBar(
      key: ValueKey('mini-player-${theme.palette.brightness.name}'),
    );

    // 玻璃皮肤：全站铺氛围底，玻璃才有东西可透（否则会退化成白卡）。
    final glass = ArchiveSkinActive.skinOf(context).isGlass;

    // 玻璃皮肤下迷你条与 Dock 是**浮层**：内容从它们下面滚过去，
    // 玻璃里透出的才是正下方的页面内容（而不是一块空白氛围底）。
    // 浮层约 150px 高，用 MediaQuery 底部 padding 把滚动末尾的留白补出来，
    // 否则最后一行会被永久压在 Dock 下面。
    Widget tab = _TabTransition(
      index: index,
      prevIndex: _prevIndex,
      child: widget.child,
    );
    if (glass) {
      final mq = MediaQuery.of(context);
      tab = MediaQuery(
        data: mq.copyWith(
          padding: mq.padding.copyWith(bottom: mq.padding.bottom + 150),
        ),
        child: tab,
      );
    }

    final content = glass
        ? Stack(
            children: [
              Positioned.fill(child: tab),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    miniBar,
                    if (isMainTab) dockBar,
                  ],
                ),
              ),
            ],
          )
        : Column(
            children: [
              Expanded(child: tab),
              miniBar,
            ],
          );

    return Scaffold(
      backgroundColor: magi ? Colors.transparent : theme.bg,
      body: _MagiShellBody(
        enabled: magi,
        child: glass ? GlassAmbientBackdrop(child: content) : content,
      ),
      bottomNavigationBar: (!glass && isMainTab) ? dockBar : null,
    );
  }
}

/// Desktop sidebar content pane: fade-in + light horizontal drift.
///
/// Same contract as [_TabTransition]: never change the wrapper tree shape
/// around [child] — settle 时拆包装会让子树重挂，进页末尾抖一下。
/// Settled 值用 identity（opacity 1 / dx 0 / Clip.none），不叠额外 layer。
class _DesktopNavTransition extends StatelessWidget {
  const _DesktopNavTransition({
    required this.animation,
    required this.direction,
    required this.child,
  });

  /// 0 = entering, 1 = settled.
  final Animation<double> animation;

  /// +1 when moving down the rail, -1 when moving up.
  final double direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        final settled = t >= 1.0;
        final eased = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
        // Keep a floor so the pane never flashes pure background mid-switch.
        final opacity = settled ? 1.0 : (0.18 + 0.82 * eased).clamp(0.0, 1.0);
        final dx = settled ? 0.0 : direction * 14.0 * (1.0 - eased);
        // 包装树恒定：settle 时若拆掉 ClipRect/Opacity/Transform 直接 return child，
        // 子树会重挂，侧栏切页末尾抖一下。Clip.none 保留 FM 黑胶等溢出绘制。
        return ClipRect(
          clipBehavior: settled ? Clip.none : Clip.hardEdge,
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(offset: Offset(dx, 0), child: child),
          ),
        );
      },
      child: child,
    );
  }
}

/// Spaces-like content transition.
///
/// Important: keep the wrapper tree shape constant around [child] and never
/// change the child's GlobalKey identity — IndexedStack must stay mounted
/// or pages end up permanently offset/clipped. Settled 用 identity 值，不拆包装。
class _TabTransition extends StatefulWidget {
  const _TabTransition({
    required this.child,
    required this.index,
    required this.prevIndex,
  });

  final Widget child;
  final int index;
  final int prevIndex;

  @override
  State<_TabTransition> createState() => _TabTransitionState();
}

class _TabTransitionState extends State<_TabTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _fromIndex = 0;

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.prevIndex;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void didUpdateWidget(covariant _TabTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      _fromIndex = oldWidget.index;
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final animating = _ctrl.isAnimating && _ctrl.value < 1.0;
        final t = Curves.easeOutCubic.transform(_ctrl.value.clamp(0.0, 1.0));
        final forward = widget.index >= _fromIndex;
        final dx = animating ? (forward ? 24.0 : -24.0) * (1 - t) : 0.0;
        final opacity = animating ? (0.35 + 0.65 * t).clamp(0.0, 1.0) : 1.0;
        final scale = animating ? 0.98 + 0.02 * t : 1.0;
        // 包装树恒定（同 _DesktopNavTransition）：settle 时拆包装会重挂子树、抖一下。
        return ClipRect(
          clipBehavior: animating ? Clip.hardEdge : Clip.none,
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(dx, 0),
              child: Transform.scale(scale: scale, child: widget.child),
            ),
          ),
        );
      },
    );
  }
}

/// Custom bottom bar: Dock magnification around the selected tab + bounce.
class _DockNavBar extends StatelessWidget {
  const _DockNavBar({
    required this.index,
    required this.bounce,
    required this.tabs,
    required this.onTap,
  });

  final int index;
  final Animation<double> bounce;
  final List<(IconData, IconData, String)> tabs;
  final ValueChanged<int> onTap;

  double _dockScale(int i) {
    final dist = (i - index).abs();
    final base = switch (dist) {
      0 => 1.28,
      1 => 1.08,
      _ => 1.0,
    };
    if (dist != 0) return base;
    // easeOutBack overshoots past 1 — that IS the Dock bounce.
    final t = bounce.value.clamp(0.0, 1.4);
    final overshoot = t <= 0
        ? 0.0
        : Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
    return (base + (overshoot - 1.0) * 0.35).clamp(0.95, 1.55);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final skin = ArchiveSkinActive.skinOf(context);
    final ev = context.eva;
    final skinned = skin.isArchiveStyle;
    final magi = skin.isEva;
    final items = AnimatedBuilder(
      animation: bounce,
      builder: (context, _) {
        return Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _DockItem(
                  icon: i == index ? tabs[i].$2 : tabs[i].$1,
                  label: tabs[i].$3,
                  selected: i == index,
                  skinned: skinned,
                  isMagi: skin.isEva,
                  scale: _dockScale(i),
                  onTap: () => onTap(i),
                ),
              ),
          ],
        );
      },
    );

    // 玻璃皮肤：Dock 做成悬浮胶囊（薄档），底部留出氛围底呼吸位。
    // 高度对齐迷你播放条（内容 54 + 上下留白 = 62），Dock 不再比它高一截。
    if (skin.isGlass) {
      return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: LiquidGlass(
          tier: GlassTier.thin,
          radius: 24,
          padding: EdgeInsets.zero,
          child: SizedBox(height: 54, child: items),
        ),
      );
    }

    // 默认皮肤：改版前的贴底不透明条，无分隔线、无浮起；选中只靠缩放回弹表达。
    return Container(
      decoration: BoxDecoration(
        color: magi ? ev.bgBase : theme.bg,
        border: skinned
            ? Border(
                top: BorderSide(
                  color: magi ? ev.textPrimary : theme.divider,
                  width: magi ? 2 : 1,
                ),
              )
            : null,
      ),
      // 整条高度 = 54 + 8 = 62，与迷你播放条同高（64 → 54 的收紧只动垂直留白，
      // 图标 24 / 文字 10 的字号与选中缩放都没变）。
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: SafeArea(top: false, child: SizedBox(height: 54, child: items)),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.skinned,
    required this.isMagi,
    required this.scale,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool skinned;
  final bool isMagi;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final skinned = ArchiveSkinActive.of(context);
    final tabLabel = !skinned
        ? label
        : isMagi
        ? '[ $label ]'
        : label;
    return InkWell(
      onTap: onTap,
      borderRadius: skinned
          ? BorderRadius.zero
          : BorderRadius.circular(OvertoneRadius.tile),
      child: Container(
        decoration: skinned
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected ? theme.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
              )
            : null,
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Fixed slot so neighbors don't jump layout while scaling.
              SizedBox(
                height: 32,
                child: Center(
                  child: Transform.scale(
                    scale: scale.clamp(0.9, 1.45),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      child: skinned
                          ? TweenAnimationBuilder<Color?>(
                              tween: ColorTween(
                                end: selected
                                    ? theme.primary
                                    : theme.textTertiary,
                              ),
                              duration: const Duration(milliseconds: 150),
                              builder: (context, color, _) =>
                                  Icon(icon, size: 24, color: color),
                            )
                          : Icon(
                              icon,
                              size: 24,
                              color: selected
                                  ? theme.primary
                                  : theme.textTertiary,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              if (skinned)
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  style: theme.caption.copyWith(
                    fontSize: 10,
                    height: 1.1,
                    letterSpacing: 0.6,
                    fontWeight: selected ? FontWeight.w700 : null,
                    color: selected ? theme.primary : theme.textTertiary,
                  ),
                  child: Text(
                    tabLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              else
                Text(
                  tabLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.caption.copyWith(
                    fontSize: 10,
                    height: 1.1,
                    color: selected ? theme.primary : theme.textTertiary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// MAGI 皮肤下给整个外壳垫一层氛围底板；标准 / 瑞士皮肤保持原样。
class _MagiShellBody extends StatelessWidget {
  const _MagiShellBody({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return enabled ? MagiBackdrop(child: child) : child;
  }
}
