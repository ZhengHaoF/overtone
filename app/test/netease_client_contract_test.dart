import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';
import 'package:overtone/core/api/netease/netease_endpoints.dart';
import 'package:overtone/core/api/netease/netease_xeapi.dart';

/// C5 参数契约：逐口对齐 api-enhanced `module/*.js`。
/// 公开 static builder 就是为了让这些常量型契约能被单测钉死。
void main() {
  group('相似推荐（module/simi_*.js）', () {
    test('simiParams：songid + limit + offset', () {
      expect(NeteaseClient.simiParams(seed: 42), {
        'songid': 42,
        'limit': 50,
        'offset': 0,
      });
      expect(NeteaseClient.simiParams(seed: 42, limit: 10, offset: 20), {
        'songid': 42,
        'limit': 10,
        'offset': 20,
      });
    });

    test('端点路径与 module 一致', () {
      expect(NeteaseEndpoints.simiSong, '/api/v1/discovery/simiSong');
      expect(NeteaseEndpoints.simiArtist, '/api/discovery/simiArtist');
      expect(NeteaseEndpoints.simiPlaylist, '/api/discovery/simiPlaylist');
      expect(NeteaseEndpoints.simiMv, '/api/discovery/simiMV');
      expect(NeteaseEndpoints.simiUser, '/api/discovery/simiUser');
    });
  });

  group('日推负反馈（module/recommend_songs_dislike.js）', () {
    test('resId / resType=4 / sceneType=1', () {
      expect(NeteaseClient.recommendDislikeParams(123), {
        'resId': 123,
        'resType': 4,
        'sceneType': 1,
      });
    });
  });

  group('心动模式（module/playmode_intelligence_list.js）', () {
    test('默认形态：type=fromPlayOne、playlistId 空串、startMusicId=自身', () {
      expect(NeteaseClient.intelligenceParams(songId: 7), {
        'songId': 7,
        'type': 'fromPlayOne',
        'playlistId': '',
        'startMusicId': 7,
        'count': 1,
      });
    });

    test('带歌单与起点覆盖', () {
      expect(
        NeteaseClient.intelligenceParams(
          songId: 7,
          playlistId: 99,
          startMusicId: 8,
          count: 3,
        ),
        {
          'songId': 7,
          'type': 'fromPlayOne',
          'playlistId': 99,
          'startMusicId': 8,
          'count': 3,
        },
      );
    });
  });

  group('听歌上报（module/scrobble.js 两跳）', () {
    test('startplay：mainsite/mainsiteWeb/content=id=sourceid', () {
      final params = NeteaseClient.scrobbleStartplayParams(
        songId: 501,
        sourceId: 501,
      );
      final logs = jsonDecode(params['logs'] as String) as List;
      expect(logs, hasLength(1));
      final entry = logs.single as Map<String, dynamic>;
      expect(entry['action'], 'startplay');
      expect(entry['json'], {
        'id': 501,
        'type': 'song',
        'mainsite': '1',
        'mainsiteWeb': '1',
        'content': 'id=501',
      });
    });

    test('play：end=playend / source=list / time=实听秒数', () {
      final params = NeteaseClient.scrobblePlayParams(
        songId: 501,
        sourceId: 502,
        time: 33,
      );
      final logs = jsonDecode(params['logs'] as String) as List;
      final entry = logs.single as Map<String, dynamic>;
      expect(entry['action'], 'play');
      expect(entry['json'], {
        'download': 0,
        'end': 'playend',
        'id': 501,
        'sourceId': 502,
        'time': 33,
        'type': 'song',
        'wifi': 0,
        'source': 'list',
        'mainsite': '1',
        'mainsiteWeb': '1',
        'content': 'id=502',
      });
    });
  });

  group('xeapi 相关契约', () {
    test('端点与握手路径', () {
      expect(NeteaseEndpoints.xeapiSkGet, '/api/bsr/sk/get');
      expect(NeteaseEndpoints.registerAnonymous, '/api/register/anonimous');
      expect(NeteaseEndpoints.dislikeList, '/api/music/dislike/get');
      expect(NeteaseEndpoints.loginRefresh, '/api/login/token/refresh');
      expect(NeteaseEndpoints.weblog, '/api/feedback/weblog');
      expect(NeteaseEndpoints.clientLogHost, 'https://clientlog.music.163.com');
    });

    test('anonymousUsername = base64(deviceId + " " + base64(md5))', () {
      final device = 'A' * 52;
      final decoded = utf8.decode(base64.decode(
        NeteaseXeapi.anonymousUsername(device),
      ));
      final parts = decoded.split(' ');
      expect(parts, hasLength(2));
      expect(parts.first, device);
      expect(base64.decode(parts.last), hasLength(16));
    });

    test('checkToken 是 api-enhanced APP_CONF 的静态值（非空且未截断）', () {
      expect(NeteaseClient.checkToken, hasLength(170));
      expect(NeteaseClient.checkToken.startsWith('9ca17ae2e6ffcda1'), isTrue);
    });
  });
}