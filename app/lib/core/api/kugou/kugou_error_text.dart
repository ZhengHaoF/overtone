/// 酷狗网关 `error_code` → 用户可读文案。
///
/// 各数据仓库（用户歌单 / 云盘 / 关注 …）共用同一份映射：同一条上游错误不论
/// 从哪个入口冒出来都是同一句话，避免各自写一份 `switch (code)` 后逐渐漂移。
library;

import 'package:overtone/l10n/l10n.dart';

/// Maps Kugou gateway error_code to a user-facing message.
String describeKugouErrorCode(int? code, {String? fallback}) {
  final fallbackText = fallback ?? l10n.qingQiuShiBai;
  switch (code) {
    case 20006:
      return l10n.qianMingJiaoYanShiBai20006;
    case 20010:
      return l10n.qingQiuCanShuQueShi20010;
    case 20017:
      return l10n.yunDuanGeDanJianQuanShiBai20017QingTuiChuHouChon;
    case 20018:
      return l10n.dengLuTaiWuXiao20018QingTuiChuHouChongXinDengLu;
    case 20028:
      return l10n.chuFaAnQuanJiaoYanSsa20028QingChongXinDengLuHouZ;
    default:
      return code == null ? fallbackText : '$fallbackText（$code）';
  }
}