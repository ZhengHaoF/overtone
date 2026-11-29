import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/overtone_tokens.dart';
import '../../core/theme/overtone_theme.dart';
import '../../shared/widgets/smooth_scroll.dart';
import 'netease_login_controller.dart';
import 'package:overtone/l10n/l10n.dart';

/// 网易云扫码登录页（与酷狗 [LoginPage] 分开，两套账号互不影响）。
class NeteaseLoginPage extends ConsumerStatefulWidget {
  const NeteaseLoginPage({super.key, this.forceRelogin = false});

  /// 设置页「切换账号」传入：无视已登录态直接出新码（扫码后顶替旧账号）。
  final bool forceRelogin;

  @override
  ConsumerState<NeteaseLoginPage> createState() => _NeteaseLoginPageState();
}

class _NeteaseLoginPageState extends ConsumerState<NeteaseLoginPage> {
  /// 进页时是否处于未登录态。只有「未登录 → 登录成功」才自动返回，
  /// 避免「已登录进页看账号/退出」被立刻弹回。
  bool _sawLoggedOut = false;

  /// 未登录时的登录方式：false=扫码，true=手机号验证码。
  bool _smsTab = false;

  @override
  void initState() {
    super.initState();
    _sawLoggedOut = !ref.read(neteaseLoginControllerProvider).isLogged;
    // 进页即初始化：已登录只回显账号，未登录才拉二维码。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = ref.read(neteaseLoginControllerProvider.notifier);
      if (widget.forceRelogin) {
        c.startQr();
      } else {
        c.bootstrap();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final state = ref.watch(neteaseLoginControllerProvider);
    final controller = ref.read(neteaseLoginControllerProvider.notifier);

    // 扫码/手机确认成功后自动返回上一页。
    //
    // 之前这里只在「退出登录」时 pop，登录成功只把页面切成账号卡片，
    // 用户手机确认后看到页面没反应，以为没登上。
    ref.listen(neteaseLoginControllerProvider, (prev, next) {
      if (!_sawLoggedOut || !next.isLogged) return;
      _sawLoggedOut = false;
      if (context.canPop()) context.pop();
    });

    return Scaffold(
      appBar: AppBar(title:  Text(context.l10n.wangYiYunZhangHao)),
      body: SmoothSingleChildScrollView(
        padding: const EdgeInsets.all(OvertoneSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.isLogged) ...[
              _AccountCard(
                nickname: state.account!.nickname,
                userId: state.account!.userId,
                isVip: state.account!.isVip,
                onLogout: () async {
                  await controller.logout();
                  if (context.mounted) context.pop();
                },
              ),
            ] else ...[
              Row(
                children: [
                  ChoiceChip(
                    label: Text(context.l10n.saoMaDengLu),
                    selected: !_smsTab,
                    onSelected: (_) => setState(() => _smsTab = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(context.l10n.shouJiHaoDengLu),
                    selected: _smsTab,
                    onSelected: (_) => setState(() => _smsTab = true),
                  ),
                ],
              ),
              const SizedBox(height: OvertoneSpacing.lg),
              if (!_smsTab) ...[
                Text(context.l10n.wangYiYunSaoMaDengLu, style: theme.section),
                const SizedBox(height: 8),
                Text(
                  context.l10n.daKaiShouJiWangYiYunYinYueAppSaoYiSaoSaoMiaoXiaF,
                  style: theme.caption,
                ),
                const SizedBox(height: OvertoneSpacing.xxl),
                Center(
                  child: _QrArea(state: state, onRefresh: controller.startQr),
                ),
              ] else
                _PhoneLoginForm(controller: controller, state: state),
            ],
            const SizedBox(height: OvertoneSpacing.xl),
            Container(
              padding: const EdgeInsets.all(OvertoneSpacing.md),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(OvertoneRadius.tile),
              ),
              child: Text(
                context.l10n.shuoMingDengLuJinZouWangYiYunZhenShiWangGuan,
                style: theme.caption.copyWith(
                  color: theme.textTertiary,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 手机号 + 短信验证码登录（扫码被服务端 8821 拒掉时的可用路径）。
class _PhoneLoginForm extends ConsumerStatefulWidget {
  const _PhoneLoginForm({required this.controller, required this.state});

  final NeteaseLoginController controller;
  final NeteaseLoginState state;

  @override
  ConsumerState<_PhoneLoginForm> createState() => _PhoneLoginFormState();
}

class _PhoneLoginFormState extends ConsumerState<_PhoneLoginForm> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim();
    if (phone.length < 6) return;
    final ok = await widget.controller.sendSmsCode(phone);
    if (!mounted) return;
    setState(() => _sent = ok);
  }

  Future<void> _login() async {
    final phone = _phone.text.trim();
    final code = _code.text.trim();
    if (phone.isEmpty || code.isEmpty) return;
    await widget.controller.loginBySms(phone, code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final state = widget.state;
    final busy = state.smsSending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: context.l10n.shouJiHao,
            prefixText: '+86 ',
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: context.l10n.yanZhengMa,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: busy ? null : _sendCode,
              child: Text(
                _sent
                    ? context.l10n.yanZhengMaYiFaSong
                    : context.l10n.faSongYanZhengMa,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _login,
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.l10n.dengLu),
        ),
        if (state.errorMessage.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            state.errorMessage,
            style: theme.caption.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

class _QrArea extends StatelessWidget {
  const _QrArea({required this.state, required this.onRefresh});

  final NeteaseLoginState state;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final phase = state.phase;

    if (phase == NeteaseQrPhase.loading || phase == NeteaseQrPhase.idle) {
      return const CircularProgressIndicator();
    }
    if (phase == NeteaseQrPhase.expired) {
      return _StatusBox(
        icon: Icons.qr_code_2_rounded,
        message: context.l10n.erWeiMaYiGuoQi,
        actionLabel: context.l10n.shuaXin,
        onAction: onRefresh,
      );
    }
    if (phase == NeteaseQrPhase.error) {
      return _StatusBox(
        icon: Icons.wifi_off_rounded,
        message: state.errorMessage.isEmpty
            ? context.l10n.erWeiMaJiaZaiShiBai
            : state.errorMessage,
        actionLabel: context.l10n.chongShi,
        onAction: onRefresh,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(OvertoneSpacing.md),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(OvertoneRadius.card),
          ),
          child: QrImageView(
            data: state.qrContentUrl,
            size: 220,
            backgroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: OvertoneSpacing.lg),
        Text(
          switch (phase) {
            NeteaseQrPhase.scanned => context.l10n.yiSaoMaQingZaiShouJiShangQueRen,
            NeteaseQrPhase.success => context.l10n.dengLuChengGong,
            _ => context.l10n.qingYongWangYiYunYinYueAppSaoMaDengLu,
          },
          style: theme.body,
        ),
        if (phase == NeteaseQrPhase.waiting) ...[
          const SizedBox(height: 8),
          Text(context.l10n.mei2MiaoZiDongJianCe, style: theme.caption),
        ],
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.nickname,
    required this.userId,
    required this.isVip,
    required this.onLogout,
  });

  final String nickname;
  final String userId;
  final bool isVip;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.l10n.yiDengLu, style: theme.section),
        const SizedBox(height: OvertoneSpacing.md),
        Material(
          color: theme.surface,
          borderRadius: BorderRadius.circular(OvertoneRadius.card),
          child: ListTile(
            leading: Icon(
              Icons.account_circle_rounded,
              size: 48,
              color: theme.primary,
            ),
            title: Text(nickname, style: theme.body),
            subtitle: Text(
              'UID $userId${isVip ? ' · VIP' : ''}',
              style: theme.caption,
            ),
            trailing: TextButton(
              onPressed: onLogout,
              child:  Text(context.l10n.tuiChuDengLu),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 48, color: theme.textTertiary),
        const SizedBox(height: OvertoneSpacing.md),
        Text(message, style: theme.caption, textAlign: TextAlign.center),
        const SizedBox(height: OvertoneSpacing.lg),
        FilledButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    );
  }
}
