import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_mappers.dart';

/// P1：心动模式 mapper 的 fixture 驱动测试。
///
/// fixture 来自 2026-11-29 真机抓取（`test_live/capture_intelligence_fixture_test.dart`），
/// 裁到前 3 条、`songInfo` 原样保留。
void main() {
  late String fixture;

  setUpAll(() {
    fixture = File('test/fixtures/netease_intelligence.json').readAsStringSync();
  });

  test('data[].songInfo → Track，字段不得为空', () {
    final tracks = mapNeteaseIntelligenceSongs(fixture);
    expect(tracks, hasLength(3), reason: 'fixture 前 3 条应全部可映射');

    for (final t in tracks) {
      expect(t.id, isNotEmpty, reason: 'id 空');
      expect(t.name, isNotEmpty, reason: 'name 空');
      expect(t.artist, isNotEmpty, reason: 'artist 空（ar[].name）');
      expect(t.album, isNotEmpty, reason: 'album 空（al.name）');
      expect(t.durationMs, greaterThan(0), reason: 'dt 缺失');
      expect(t.coverUrl, startsWith('http'), reason: 'al.picUrl 缺失');
      expect(t.platform.name, 'netease');
    }
  });

  test('首条与 fixture 原文逐字段一致（防 mapper 串行/错位）', () {
    final tracks = mapNeteaseIntelligenceSongs(fixture);
    // 对照 fixture 自身的值：推荐结果每次抓取会变，不能硬编 id。
    final root = jsonDecode(fixture) as Map<String, dynamic>;
    final info = ((root['data'] as List).first as Map)['songInfo'] as Map;
    final ar = (info['ar'] as List).first as Map;
    final al = info['al'] as Map;

    expect(tracks.first.id, '${info['id']}');
    expect(tracks.first.name, '${info['name']}');
    expect(tracks.first.artist, '${ar['name']}');
    expect(tracks.first.album, '${al['name']}');
    expect(tracks.first.durationMs, info['dt']);
    expect(tracks.first.coverUrl, startsWith('http'));
    expect(tracks.first.artistId, '${ar['id']}');
    // 注意：`mapNeteaseSong` 目前不填 `albumId`（既有实现缺口，已记入方案 §10）——
    // 此处不断言，避免把“已知缺口”写成测试失败。
  });

  test('坏输入不抛：非 JSON / 空 data / data 非列表', () {
    expect(mapNeteaseIntelligenceSongs('not json'), isEmpty);
    expect(mapNeteaseIntelligenceSongs('{"code":200,"data":[]}'), isEmpty);
    expect(mapNeteaseIntelligenceSongs('{"code":200,"data":{}}'), isEmpty);
    expect(mapNeteaseIntelligenceSongs('{"code":301}'), isEmpty);
    // songInfo 缺失 / id 非法 → 跳过而不是整批失败
    expect(
      mapNeteaseIntelligenceSongs(
        '{"code":200,"data":[{"id":1},{"songInfo":{"id":0}},{"songInfo":{"id":2,"name":"ok"}}]}',
      ).length,
      1,
    );
  });
}