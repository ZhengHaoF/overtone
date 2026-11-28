// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'overtone_db.dart';

// ignore_for_file: type=lint
class $QueueTracksTable extends QueueTracks
    with TableInfo<$QueueTracksTable, QueueTrack> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QueueTracksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _trackMetadataMeta = const VerificationMeta(
    'trackMetadata',
  );
  @override
  late final GeneratedColumn<String> trackMetadata = GeneratedColumn<String>(
    'track_metadata',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta(
    'trackId',
  );
  @override
  late final GeneratedColumn<String> trackId = GeneratedColumn<String>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  @override
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  @override
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hashMeta = const VerificationMeta('hash');
  @override
  late final GeneratedColumn<String> hash = GeneratedColumn<String>(
    'hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumIdMeta = const VerificationMeta(
    'albumId',
  );
  @override
  late final GeneratedColumn<String> albumId = GeneratedColumn<String>(
    'album_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mixSongIdMeta = const VerificationMeta(
    'mixSongId',
  );
  @override
  late final GeneratedColumn<String> mixSongId = GeneratedColumn<String>(
    'mix_song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _qualityMeta = const VerificationMeta(
    'quality',
  );
  @override
  late final GeneratedColumn<String> quality = GeneratedColumn<String>(
    'quality',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isVipMeta = const VerificationMeta('isVip');
  @override
  late final GeneratedColumn<bool> isVip = GeneratedColumn<bool>(
    'is_vip',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_vip" IN (0, 1))',
    ),
  );
  static const VerificationMeta _platformNameMeta = const VerificationMeta(
    'platformName',
  );
  @override
  late final GeneratedColumn<String> platformName = GeneratedColumn<String>(
    'platform_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('kugou'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    trackMetadata,
    position,
    trackId,
    name,
    artist,
    album,
    coverUrl,
    durationMs,
    hash,
    albumId,
    mixSongId,
    quality,
    isVip,
    platformName,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'queue_tracks';
  @override
  VerificationContext validateIntegrity(
    Insertable<QueueTrack> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('track_metadata')) {
      context.handle(
        _trackMetadataMeta,
        trackMetadata.isAcceptableOrUnknown(
          data['track_metadata']!,
          _trackMetadataMeta,
        ),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('track_id')) {
      context.handle(
        _trackIdMeta,
        trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta),
      );
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(
        _artistMeta,
        artist.isAcceptableOrUnknown(data['artist']!, _artistMeta),
      );
    } else if (isInserting) {
      context.missing(_artistMeta);
    }
    if (data.containsKey('album')) {
      context.handle(
        _albumMeta,
        album.isAcceptableOrUnknown(data['album']!, _albumMeta),
      );
    } else if (isInserting) {
      context.missing(_albumMeta);
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_coverUrlMeta);
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('hash')) {
      context.handle(
        _hashMeta,
        hash.isAcceptableOrUnknown(data['hash']!, _hashMeta),
      );
    } else if (isInserting) {
      context.missing(_hashMeta);
    }
    if (data.containsKey('album_id')) {
      context.handle(
        _albumIdMeta,
        albumId.isAcceptableOrUnknown(data['album_id']!, _albumIdMeta),
      );
    } else if (isInserting) {
      context.missing(_albumIdMeta);
    }
    if (data.containsKey('mix_song_id')) {
      context.handle(
        _mixSongIdMeta,
        mixSongId.isAcceptableOrUnknown(data['mix_song_id']!, _mixSongIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mixSongIdMeta);
    }
    if (data.containsKey('quality')) {
      context.handle(
        _qualityMeta,
        quality.isAcceptableOrUnknown(data['quality']!, _qualityMeta),
      );
    } else if (isInserting) {
      context.missing(_qualityMeta);
    }
    if (data.containsKey('is_vip')) {
      context.handle(
        _isVipMeta,
        isVip.isAcceptableOrUnknown(data['is_vip']!, _isVipMeta),
      );
    } else if (isInserting) {
      context.missing(_isVipMeta);
    }
    if (data.containsKey('platform_name')) {
      context.handle(
        _platformNameMeta,
        platformName.isAcceptableOrUnknown(
          data['platform_name']!,
          _platformNameMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {position};
  @override
  QueueTrack map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueueTrack(
      trackMetadata: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_metadata'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      trackId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      artist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist'],
      )!,
      album: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      hash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash'],
      )!,
      albumId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album_id'],
      )!,
      mixSongId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mix_song_id'],
      )!,
      quality: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quality'],
      )!,
      isVip: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_vip'],
      )!,
      platformName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform_name'],
      )!,
    );
  }

  @override
  $QueueTracksTable createAlias(String alias) {
    return $QueueTracksTable(attachedDatabase, alias);
  }
}

class QueueTrack extends DataClass implements Insertable<QueueTrack> {
  final String trackMetadata;
  final int position;
  final String trackId;
  final String name;
  final String artist;
  final String album;
  final String coverUrl;
  final int durationMs;
  final String hash;
  final String albumId;
  final String mixSongId;
  final String quality;
  final bool isVip;

  /// MusicPlatform.wireName；旧库迁移默认 kugou。
  final String platformName;
  const QueueTrack({
    required this.trackMetadata,
    required this.position,
    required this.trackId,
    required this.name,
    required this.artist,
    required this.album,
    required this.coverUrl,
    required this.durationMs,
    required this.hash,
    required this.albumId,
    required this.mixSongId,
    required this.quality,
    required this.isVip,
    required this.platformName,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['track_metadata'] = Variable<String>(trackMetadata);
    map['position'] = Variable<int>(position);
    map['track_id'] = Variable<String>(trackId);
    map['name'] = Variable<String>(name);
    map['artist'] = Variable<String>(artist);
    map['album'] = Variable<String>(album);
    map['cover_url'] = Variable<String>(coverUrl);
    map['duration_ms'] = Variable<int>(durationMs);
    map['hash'] = Variable<String>(hash);
    map['album_id'] = Variable<String>(albumId);
    map['mix_song_id'] = Variable<String>(mixSongId);
    map['quality'] = Variable<String>(quality);
    map['is_vip'] = Variable<bool>(isVip);
    map['platform_name'] = Variable<String>(platformName);
    return map;
  }

  QueueTracksCompanion toCompanion(bool nullToAbsent) {
    return QueueTracksCompanion(
      trackMetadata: Value(trackMetadata),
      position: Value(position),
      trackId: Value(trackId),
      name: Value(name),
      artist: Value(artist),
      album: Value(album),
      coverUrl: Value(coverUrl),
      durationMs: Value(durationMs),
      hash: Value(hash),
      albumId: Value(albumId),
      mixSongId: Value(mixSongId),
      quality: Value(quality),
      isVip: Value(isVip),
      platformName: Value(platformName),
    );
  }

  factory QueueTrack.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueueTrack(
      trackMetadata: serializer.fromJson<String>(json['trackMetadata']),
      position: serializer.fromJson<int>(json['position']),
      trackId: serializer.fromJson<String>(json['trackId']),
      name: serializer.fromJson<String>(json['name']),
      artist: serializer.fromJson<String>(json['artist']),
      album: serializer.fromJson<String>(json['album']),
      coverUrl: serializer.fromJson<String>(json['coverUrl']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      hash: serializer.fromJson<String>(json['hash']),
      albumId: serializer.fromJson<String>(json['albumId']),
      mixSongId: serializer.fromJson<String>(json['mixSongId']),
      quality: serializer.fromJson<String>(json['quality']),
      isVip: serializer.fromJson<bool>(json['isVip']),
      platformName: serializer.fromJson<String>(json['platformName']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'trackMetadata': serializer.toJson<String>(trackMetadata),
      'position': serializer.toJson<int>(position),
      'trackId': serializer.toJson<String>(trackId),
      'name': serializer.toJson<String>(name),
      'artist': serializer.toJson<String>(artist),
      'album': serializer.toJson<String>(album),
      'coverUrl': serializer.toJson<String>(coverUrl),
      'durationMs': serializer.toJson<int>(durationMs),
      'hash': serializer.toJson<String>(hash),
      'albumId': serializer.toJson<String>(albumId),
      'mixSongId': serializer.toJson<String>(mixSongId),
      'quality': serializer.toJson<String>(quality),
      'isVip': serializer.toJson<bool>(isVip),
      'platformName': serializer.toJson<String>(platformName),
    };
  }

  QueueTrack copyWith({
    String? trackMetadata,
    int? position,
    String? trackId,
    String? name,
    String? artist,
    String? album,
    String? coverUrl,
    int? durationMs,
    String? hash,
    String? albumId,
    String? mixSongId,
    String? quality,
    bool? isVip,
    String? platformName,
  }) => QueueTrack(
    trackMetadata: trackMetadata ?? this.trackMetadata,
    position: position ?? this.position,
    trackId: trackId ?? this.trackId,
    name: name ?? this.name,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    coverUrl: coverUrl ?? this.coverUrl,
    durationMs: durationMs ?? this.durationMs,
    hash: hash ?? this.hash,
    albumId: albumId ?? this.albumId,
    mixSongId: mixSongId ?? this.mixSongId,
    quality: quality ?? this.quality,
    isVip: isVip ?? this.isVip,
    platformName: platformName ?? this.platformName,
  );
  QueueTrack copyWithCompanion(QueueTracksCompanion data) {
    return QueueTrack(
      trackMetadata: data.trackMetadata.present
          ? data.trackMetadata.value
          : this.trackMetadata,
      position: data.position.present ? data.position.value : this.position,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      name: data.name.present ? data.name.value : this.name,
      artist: data.artist.present ? data.artist.value : this.artist,
      album: data.album.present ? data.album.value : this.album,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      hash: data.hash.present ? data.hash.value : this.hash,
      albumId: data.albumId.present ? data.albumId.value : this.albumId,
      mixSongId: data.mixSongId.present ? data.mixSongId.value : this.mixSongId,
      quality: data.quality.present ? data.quality.value : this.quality,
      isVip: data.isVip.present ? data.isVip.value : this.isVip,
      platformName: data.platformName.present
          ? data.platformName.value
          : this.platformName,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueueTrack(')
          ..write('trackMetadata: $trackMetadata, ')
          ..write('position: $position, ')
          ..write('trackId: $trackId, ')
          ..write('name: $name, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationMs: $durationMs, ')
          ..write('hash: $hash, ')
          ..write('albumId: $albumId, ')
          ..write('mixSongId: $mixSongId, ')
          ..write('quality: $quality, ')
          ..write('isVip: $isVip, ')
          ..write('platformName: $platformName')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    trackMetadata,
    position,
    trackId,
    name,
    artist,
    album,
    coverUrl,
    durationMs,
    hash,
    albumId,
    mixSongId,
    quality,
    isVip,
    platformName,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueueTrack &&
          other.trackMetadata == this.trackMetadata &&
          other.position == this.position &&
          other.trackId == this.trackId &&
          other.name == this.name &&
          other.artist == this.artist &&
          other.album == this.album &&
          other.coverUrl == this.coverUrl &&
          other.durationMs == this.durationMs &&
          other.hash == this.hash &&
          other.albumId == this.albumId &&
          other.mixSongId == this.mixSongId &&
          other.quality == this.quality &&
          other.isVip == this.isVip &&
          other.platformName == this.platformName);
}

class QueueTracksCompanion extends UpdateCompanion<QueueTrack> {
  final Value<String> trackMetadata;
  final Value<int> position;
  final Value<String> trackId;
  final Value<String> name;
  final Value<String> artist;
  final Value<String> album;
  final Value<String> coverUrl;
  final Value<int> durationMs;
  final Value<String> hash;
  final Value<String> albumId;
  final Value<String> mixSongId;
  final Value<String> quality;
  final Value<bool> isVip;
  final Value<String> platformName;
  const QueueTracksCompanion({
    this.trackMetadata = const Value.absent(),
    this.position = const Value.absent(),
    this.trackId = const Value.absent(),
    this.name = const Value.absent(),
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.hash = const Value.absent(),
    this.albumId = const Value.absent(),
    this.mixSongId = const Value.absent(),
    this.quality = const Value.absent(),
    this.isVip = const Value.absent(),
    this.platformName = const Value.absent(),
  });
  QueueTracksCompanion.insert({
    this.trackMetadata = const Value.absent(),
    this.position = const Value.absent(),
    required String trackId,
    required String name,
    required String artist,
    required String album,
    required String coverUrl,
    required int durationMs,
    required String hash,
    required String albumId,
    required String mixSongId,
    required String quality,
    required bool isVip,
    this.platformName = const Value.absent(),
  }) : trackId = Value(trackId),
       name = Value(name),
       artist = Value(artist),
       album = Value(album),
       coverUrl = Value(coverUrl),
       durationMs = Value(durationMs),
       hash = Value(hash),
       albumId = Value(albumId),
       mixSongId = Value(mixSongId),
       quality = Value(quality),
       isVip = Value(isVip);
  static Insertable<QueueTrack> custom({
    Expression<String>? trackMetadata,
    Expression<int>? position,
    Expression<String>? trackId,
    Expression<String>? name,
    Expression<String>? artist,
    Expression<String>? album,
    Expression<String>? coverUrl,
    Expression<int>? durationMs,
    Expression<String>? hash,
    Expression<String>? albumId,
    Expression<String>? mixSongId,
    Expression<String>? quality,
    Expression<bool>? isVip,
    Expression<String>? platformName,
  }) {
    return RawValuesInsertable({
      if (trackMetadata != null) 'track_metadata': trackMetadata,
      if (position != null) 'position': position,
      if (trackId != null) 'track_id': trackId,
      if (name != null) 'name': name,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (durationMs != null) 'duration_ms': durationMs,
      if (hash != null) 'hash': hash,
      if (albumId != null) 'album_id': albumId,
      if (mixSongId != null) 'mix_song_id': mixSongId,
      if (quality != null) 'quality': quality,
      if (isVip != null) 'is_vip': isVip,
      if (platformName != null) 'platform_name': platformName,
    });
  }

  QueueTracksCompanion copyWith({
    Value<String>? trackMetadata,
    Value<int>? position,
    Value<String>? trackId,
    Value<String>? name,
    Value<String>? artist,
    Value<String>? album,
    Value<String>? coverUrl,
    Value<int>? durationMs,
    Value<String>? hash,
    Value<String>? albumId,
    Value<String>? mixSongId,
    Value<String>? quality,
    Value<bool>? isVip,
    Value<String>? platformName,
  }) {
    return QueueTracksCompanion(
      trackMetadata: trackMetadata ?? this.trackMetadata,
      position: position ?? this.position,
      trackId: trackId ?? this.trackId,
      name: name ?? this.name,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      coverUrl: coverUrl ?? this.coverUrl,
      durationMs: durationMs ?? this.durationMs,
      hash: hash ?? this.hash,
      albumId: albumId ?? this.albumId,
      mixSongId: mixSongId ?? this.mixSongId,
      quality: quality ?? this.quality,
      isVip: isVip ?? this.isVip,
      platformName: platformName ?? this.platformName,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (trackMetadata.present) {
      map['track_metadata'] = Variable<String>(trackMetadata.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<String>(trackId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (hash.present) {
      map['hash'] = Variable<String>(hash.value);
    }
    if (albumId.present) {
      map['album_id'] = Variable<String>(albumId.value);
    }
    if (mixSongId.present) {
      map['mix_song_id'] = Variable<String>(mixSongId.value);
    }
    if (quality.present) {
      map['quality'] = Variable<String>(quality.value);
    }
    if (isVip.present) {
      map['is_vip'] = Variable<bool>(isVip.value);
    }
    if (platformName.present) {
      map['platform_name'] = Variable<String>(platformName.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QueueTracksCompanion(')
          ..write('trackMetadata: $trackMetadata, ')
          ..write('position: $position, ')
          ..write('trackId: $trackId, ')
          ..write('name: $name, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationMs: $durationMs, ')
          ..write('hash: $hash, ')
          ..write('albumId: $albumId, ')
          ..write('mixSongId: $mixSongId, ')
          ..write('quality: $quality, ')
          ..write('isVip: $isVip, ')
          ..write('platformName: $platformName')
          ..write(')'))
        .toString();
  }
}

class $QueueMetaTable extends QueueMeta
    with TableInfo<$QueueMetaTable, QueueMetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QueueMetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currentIndexMeta = const VerificationMeta(
    'currentIndex',
  );
  @override
  late final GeneratedColumn<int> currentIndex = GeneratedColumn<int>(
    'current_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modeMeta = const VerificationMeta('mode');
  @override
  late final GeneratedColumn<String> mode = GeneratedColumn<String>(
    'mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, currentIndex, mode];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'queue_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<QueueMetaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('current_index')) {
      context.handle(
        _currentIndexMeta,
        currentIndex.isAcceptableOrUnknown(
          data['current_index']!,
          _currentIndexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currentIndexMeta);
    }
    if (data.containsKey('mode')) {
      context.handle(
        _modeMeta,
        mode.isAcceptableOrUnknown(data['mode']!, _modeMeta),
      );
    } else if (isInserting) {
      context.missing(_modeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  QueueMetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueueMetaData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      currentIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}current_index'],
      )!,
      mode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mode'],
      )!,
    );
  }

  @override
  $QueueMetaTable createAlias(String alias) {
    return $QueueMetaTable(attachedDatabase, alias);
  }
}

class QueueMetaData extends DataClass implements Insertable<QueueMetaData> {
  final int id;
  final int currentIndex;
  final String mode;
  const QueueMetaData({
    required this.id,
    required this.currentIndex,
    required this.mode,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['current_index'] = Variable<int>(currentIndex);
    map['mode'] = Variable<String>(mode);
    return map;
  }

  QueueMetaCompanion toCompanion(bool nullToAbsent) {
    return QueueMetaCompanion(
      id: Value(id),
      currentIndex: Value(currentIndex),
      mode: Value(mode),
    );
  }

  factory QueueMetaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueueMetaData(
      id: serializer.fromJson<int>(json['id']),
      currentIndex: serializer.fromJson<int>(json['currentIndex']),
      mode: serializer.fromJson<String>(json['mode']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'currentIndex': serializer.toJson<int>(currentIndex),
      'mode': serializer.toJson<String>(mode),
    };
  }

  QueueMetaData copyWith({int? id, int? currentIndex, String? mode}) =>
      QueueMetaData(
        id: id ?? this.id,
        currentIndex: currentIndex ?? this.currentIndex,
        mode: mode ?? this.mode,
      );
  QueueMetaData copyWithCompanion(QueueMetaCompanion data) {
    return QueueMetaData(
      id: data.id.present ? data.id.value : this.id,
      currentIndex: data.currentIndex.present
          ? data.currentIndex.value
          : this.currentIndex,
      mode: data.mode.present ? data.mode.value : this.mode,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueueMetaData(')
          ..write('id: $id, ')
          ..write('currentIndex: $currentIndex, ')
          ..write('mode: $mode')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, currentIndex, mode);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueueMetaData &&
          other.id == this.id &&
          other.currentIndex == this.currentIndex &&
          other.mode == this.mode);
}

class QueueMetaCompanion extends UpdateCompanion<QueueMetaData> {
  final Value<int> id;
  final Value<int> currentIndex;
  final Value<String> mode;
  const QueueMetaCompanion({
    this.id = const Value.absent(),
    this.currentIndex = const Value.absent(),
    this.mode = const Value.absent(),
  });
  QueueMetaCompanion.insert({
    this.id = const Value.absent(),
    required int currentIndex,
    required String mode,
  }) : currentIndex = Value(currentIndex),
       mode = Value(mode);
  static Insertable<QueueMetaData> custom({
    Expression<int>? id,
    Expression<int>? currentIndex,
    Expression<String>? mode,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (currentIndex != null) 'current_index': currentIndex,
      if (mode != null) 'mode': mode,
    });
  }

  QueueMetaCompanion copyWith({
    Value<int>? id,
    Value<int>? currentIndex,
    Value<String>? mode,
  }) {
    return QueueMetaCompanion(
      id: id ?? this.id,
      currentIndex: currentIndex ?? this.currentIndex,
      mode: mode ?? this.mode,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (currentIndex.present) {
      map['current_index'] = Variable<int>(currentIndex.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(mode.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QueueMetaCompanion(')
          ..write('id: $id, ')
          ..write('currentIndex: $currentIndex, ')
          ..write('mode: $mode')
          ..write(')'))
        .toString();
  }
}

class $HistoryTracksTable extends HistoryTracks
    with TableInfo<$HistoryTracksTable, HistoryTrack> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HistoryTracksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _trackMetadataMeta = const VerificationMeta(
    'trackMetadata',
  );
  @override
  late final GeneratedColumn<String> trackMetadata = GeneratedColumn<String>(
    'track_metadata',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _playedAtMeta = const VerificationMeta(
    'playedAt',
  );
  @override
  late final GeneratedColumn<int> playedAt = GeneratedColumn<int>(
    'played_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta(
    'trackId',
  );
  @override
  late final GeneratedColumn<String> trackId = GeneratedColumn<String>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  @override
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  @override
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hashMeta = const VerificationMeta('hash');
  @override
  late final GeneratedColumn<String> hash = GeneratedColumn<String>(
    'hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumIdMeta = const VerificationMeta(
    'albumId',
  );
  @override
  late final GeneratedColumn<String> albumId = GeneratedColumn<String>(
    'album_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mixSongIdMeta = const VerificationMeta(
    'mixSongId',
  );
  @override
  late final GeneratedColumn<String> mixSongId = GeneratedColumn<String>(
    'mix_song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _qualityMeta = const VerificationMeta(
    'quality',
  );
  @override
  late final GeneratedColumn<String> quality = GeneratedColumn<String>(
    'quality',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isVipMeta = const VerificationMeta('isVip');
  @override
  late final GeneratedColumn<bool> isVip = GeneratedColumn<bool>(
    'is_vip',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_vip" IN (0, 1))',
    ),
  );
  static const VerificationMeta _platformNameMeta = const VerificationMeta(
    'platformName',
  );
  @override
  late final GeneratedColumn<String> platformName = GeneratedColumn<String>(
    'platform_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('kugou'),
  );
  static const VerificationMeta _playCountMeta = const VerificationMeta(
    'playCount',
  );
  @override
  late final GeneratedColumn<int> playCount = GeneratedColumn<int>(
    'play_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _listenedMsMeta = const VerificationMeta(
    'listenedMs',
  );
  @override
  late final GeneratedColumn<int> listenedMs = GeneratedColumn<int>(
    'listened_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    trackMetadata,
    playedAt,
    trackId,
    name,
    artist,
    album,
    coverUrl,
    durationMs,
    hash,
    albumId,
    mixSongId,
    quality,
    isVip,
    platformName,
    playCount,
    listenedMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'history_tracks';
  @override
  VerificationContext validateIntegrity(
    Insertable<HistoryTrack> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('track_metadata')) {
      context.handle(
        _trackMetadataMeta,
        trackMetadata.isAcceptableOrUnknown(
          data['track_metadata']!,
          _trackMetadataMeta,
        ),
      );
    }
    if (data.containsKey('played_at')) {
      context.handle(
        _playedAtMeta,
        playedAt.isAcceptableOrUnknown(data['played_at']!, _playedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_playedAtMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(
        _trackIdMeta,
        trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta),
      );
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(
        _artistMeta,
        artist.isAcceptableOrUnknown(data['artist']!, _artistMeta),
      );
    } else if (isInserting) {
      context.missing(_artistMeta);
    }
    if (data.containsKey('album')) {
      context.handle(
        _albumMeta,
        album.isAcceptableOrUnknown(data['album']!, _albumMeta),
      );
    } else if (isInserting) {
      context.missing(_albumMeta);
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_coverUrlMeta);
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('hash')) {
      context.handle(
        _hashMeta,
        hash.isAcceptableOrUnknown(data['hash']!, _hashMeta),
      );
    } else if (isInserting) {
      context.missing(_hashMeta);
    }
    if (data.containsKey('album_id')) {
      context.handle(
        _albumIdMeta,
        albumId.isAcceptableOrUnknown(data['album_id']!, _albumIdMeta),
      );
    } else if (isInserting) {
      context.missing(_albumIdMeta);
    }
    if (data.containsKey('mix_song_id')) {
      context.handle(
        _mixSongIdMeta,
        mixSongId.isAcceptableOrUnknown(data['mix_song_id']!, _mixSongIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mixSongIdMeta);
    }
    if (data.containsKey('quality')) {
      context.handle(
        _qualityMeta,
        quality.isAcceptableOrUnknown(data['quality']!, _qualityMeta),
      );
    } else if (isInserting) {
      context.missing(_qualityMeta);
    }
    if (data.containsKey('is_vip')) {
      context.handle(
        _isVipMeta,
        isVip.isAcceptableOrUnknown(data['is_vip']!, _isVipMeta),
      );
    } else if (isInserting) {
      context.missing(_isVipMeta);
    }
    if (data.containsKey('platform_name')) {
      context.handle(
        _platformNameMeta,
        platformName.isAcceptableOrUnknown(
          data['platform_name']!,
          _platformNameMeta,
        ),
      );
    }
    if (data.containsKey('play_count')) {
      context.handle(
        _playCountMeta,
        playCount.isAcceptableOrUnknown(data['play_count']!, _playCountMeta),
      );
    }
    if (data.containsKey('listened_ms')) {
      context.handle(
        _listenedMsMeta,
        listenedMs.isAcceptableOrUnknown(data['listened_ms']!, _listenedMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {playedAt, platformName, trackId};
  @override
  HistoryTrack map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HistoryTrack(
      trackMetadata: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_metadata'],
      )!,
      playedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}played_at'],
      )!,
      trackId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      artist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist'],
      )!,
      album: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      hash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash'],
      )!,
      albumId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album_id'],
      )!,
      mixSongId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mix_song_id'],
      )!,
      quality: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quality'],
      )!,
      isVip: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_vip'],
      )!,
      platformName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform_name'],
      )!,
      playCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}play_count'],
      )!,
      listenedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}listened_ms'],
      )!,
    );
  }

  @override
  $HistoryTracksTable createAlias(String alias) {
    return $HistoryTracksTable(attachedDatabase, alias);
  }
}

class HistoryTrack extends DataClass implements Insertable<HistoryTrack> {
  final String trackMetadata;
  final int playedAt;
  final String trackId;
  final String name;
  final String artist;
  final String album;
  final String coverUrl;
  final int durationMs;
  final String hash;
  final String albumId;
  final String mixSongId;
  final String quality;
  final bool isVip;

  /// MusicPlatform.wireName；旧库迁移默认 kugou。
  final String platformName;

  /// 本地累计播放次数（同曲重播 +1；老库迁移默认 1）。
  final int playCount;

  /// 本地累计实听毫秒（实听结算周期入账；老数据从 0 起算）。
  final int listenedMs;
  const HistoryTrack({
    required this.trackMetadata,
    required this.playedAt,
    required this.trackId,
    required this.name,
    required this.artist,
    required this.album,
    required this.coverUrl,
    required this.durationMs,
    required this.hash,
    required this.albumId,
    required this.mixSongId,
    required this.quality,
    required this.isVip,
    required this.platformName,
    required this.playCount,
    required this.listenedMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['track_metadata'] = Variable<String>(trackMetadata);
    map['played_at'] = Variable<int>(playedAt);
    map['track_id'] = Variable<String>(trackId);
    map['name'] = Variable<String>(name);
    map['artist'] = Variable<String>(artist);
    map['album'] = Variable<String>(album);
    map['cover_url'] = Variable<String>(coverUrl);
    map['duration_ms'] = Variable<int>(durationMs);
    map['hash'] = Variable<String>(hash);
    map['album_id'] = Variable<String>(albumId);
    map['mix_song_id'] = Variable<String>(mixSongId);
    map['quality'] = Variable<String>(quality);
    map['is_vip'] = Variable<bool>(isVip);
    map['platform_name'] = Variable<String>(platformName);
    map['play_count'] = Variable<int>(playCount);
    map['listened_ms'] = Variable<int>(listenedMs);
    return map;
  }

  HistoryTracksCompanion toCompanion(bool nullToAbsent) {
    return HistoryTracksCompanion(
      trackMetadata: Value(trackMetadata),
      playedAt: Value(playedAt),
      trackId: Value(trackId),
      name: Value(name),
      artist: Value(artist),
      album: Value(album),
      coverUrl: Value(coverUrl),
      durationMs: Value(durationMs),
      hash: Value(hash),
      albumId: Value(albumId),
      mixSongId: Value(mixSongId),
      quality: Value(quality),
      isVip: Value(isVip),
      platformName: Value(platformName),
      playCount: Value(playCount),
      listenedMs: Value(listenedMs),
    );
  }

  factory HistoryTrack.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HistoryTrack(
      trackMetadata: serializer.fromJson<String>(json['trackMetadata']),
      playedAt: serializer.fromJson<int>(json['playedAt']),
      trackId: serializer.fromJson<String>(json['trackId']),
      name: serializer.fromJson<String>(json['name']),
      artist: serializer.fromJson<String>(json['artist']),
      album: serializer.fromJson<String>(json['album']),
      coverUrl: serializer.fromJson<String>(json['coverUrl']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      hash: serializer.fromJson<String>(json['hash']),
      albumId: serializer.fromJson<String>(json['albumId']),
      mixSongId: serializer.fromJson<String>(json['mixSongId']),
      quality: serializer.fromJson<String>(json['quality']),
      isVip: serializer.fromJson<bool>(json['isVip']),
      platformName: serializer.fromJson<String>(json['platformName']),
      playCount: serializer.fromJson<int>(json['playCount']),
      listenedMs: serializer.fromJson<int>(json['listenedMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'trackMetadata': serializer.toJson<String>(trackMetadata),
      'playedAt': serializer.toJson<int>(playedAt),
      'trackId': serializer.toJson<String>(trackId),
      'name': serializer.toJson<String>(name),
      'artist': serializer.toJson<String>(artist),
      'album': serializer.toJson<String>(album),
      'coverUrl': serializer.toJson<String>(coverUrl),
      'durationMs': serializer.toJson<int>(durationMs),
      'hash': serializer.toJson<String>(hash),
      'albumId': serializer.toJson<String>(albumId),
      'mixSongId': serializer.toJson<String>(mixSongId),
      'quality': serializer.toJson<String>(quality),
      'isVip': serializer.toJson<bool>(isVip),
      'platformName': serializer.toJson<String>(platformName),
      'playCount': serializer.toJson<int>(playCount),
      'listenedMs': serializer.toJson<int>(listenedMs),
    };
  }

  HistoryTrack copyWith({
    String? trackMetadata,
    int? playedAt,
    String? trackId,
    String? name,
    String? artist,
    String? album,
    String? coverUrl,
    int? durationMs,
    String? hash,
    String? albumId,
    String? mixSongId,
    String? quality,
    bool? isVip,
    String? platformName,
    int? playCount,
    int? listenedMs,
  }) => HistoryTrack(
    trackMetadata: trackMetadata ?? this.trackMetadata,
    playedAt: playedAt ?? this.playedAt,
    trackId: trackId ?? this.trackId,
    name: name ?? this.name,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    coverUrl: coverUrl ?? this.coverUrl,
    durationMs: durationMs ?? this.durationMs,
    hash: hash ?? this.hash,
    albumId: albumId ?? this.albumId,
    mixSongId: mixSongId ?? this.mixSongId,
    quality: quality ?? this.quality,
    isVip: isVip ?? this.isVip,
    platformName: platformName ?? this.platformName,
    playCount: playCount ?? this.playCount,
    listenedMs: listenedMs ?? this.listenedMs,
  );
  HistoryTrack copyWithCompanion(HistoryTracksCompanion data) {
    return HistoryTrack(
      trackMetadata: data.trackMetadata.present
          ? data.trackMetadata.value
          : this.trackMetadata,
      playedAt: data.playedAt.present ? data.playedAt.value : this.playedAt,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      name: data.name.present ? data.name.value : this.name,
      artist: data.artist.present ? data.artist.value : this.artist,
      album: data.album.present ? data.album.value : this.album,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      hash: data.hash.present ? data.hash.value : this.hash,
      albumId: data.albumId.present ? data.albumId.value : this.albumId,
      mixSongId: data.mixSongId.present ? data.mixSongId.value : this.mixSongId,
      quality: data.quality.present ? data.quality.value : this.quality,
      isVip: data.isVip.present ? data.isVip.value : this.isVip,
      platformName: data.platformName.present
          ? data.platformName.value
          : this.platformName,
      playCount: data.playCount.present ? data.playCount.value : this.playCount,
      listenedMs: data.listenedMs.present
          ? data.listenedMs.value
          : this.listenedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HistoryTrack(')
          ..write('trackMetadata: $trackMetadata, ')
          ..write('playedAt: $playedAt, ')
          ..write('trackId: $trackId, ')
          ..write('name: $name, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationMs: $durationMs, ')
          ..write('hash: $hash, ')
          ..write('albumId: $albumId, ')
          ..write('mixSongId: $mixSongId, ')
          ..write('quality: $quality, ')
          ..write('isVip: $isVip, ')
          ..write('platformName: $platformName, ')
          ..write('playCount: $playCount, ')
          ..write('listenedMs: $listenedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    trackMetadata,
    playedAt,
    trackId,
    name,
    artist,
    album,
    coverUrl,
    durationMs,
    hash,
    albumId,
    mixSongId,
    quality,
    isVip,
    platformName,
    playCount,
    listenedMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HistoryTrack &&
          other.trackMetadata == this.trackMetadata &&
          other.playedAt == this.playedAt &&
          other.trackId == this.trackId &&
          other.name == this.name &&
          other.artist == this.artist &&
          other.album == this.album &&
          other.coverUrl == this.coverUrl &&
          other.durationMs == this.durationMs &&
          other.hash == this.hash &&
          other.albumId == this.albumId &&
          other.mixSongId == this.mixSongId &&
          other.quality == this.quality &&
          other.isVip == this.isVip &&
          other.platformName == this.platformName &&
          other.playCount == this.playCount &&
          other.listenedMs == this.listenedMs);
}

class HistoryTracksCompanion extends UpdateCompanion<HistoryTrack> {
  final Value<String> trackMetadata;
  final Value<int> playedAt;
  final Value<String> trackId;
  final Value<String> name;
  final Value<String> artist;
  final Value<String> album;
  final Value<String> coverUrl;
  final Value<int> durationMs;
  final Value<String> hash;
  final Value<String> albumId;
  final Value<String> mixSongId;
  final Value<String> quality;
  final Value<bool> isVip;
  final Value<String> platformName;
  final Value<int> playCount;
  final Value<int> listenedMs;
  final Value<int> rowid;
  const HistoryTracksCompanion({
    this.trackMetadata = const Value.absent(),
    this.playedAt = const Value.absent(),
    this.trackId = const Value.absent(),
    this.name = const Value.absent(),
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.hash = const Value.absent(),
    this.albumId = const Value.absent(),
    this.mixSongId = const Value.absent(),
    this.quality = const Value.absent(),
    this.isVip = const Value.absent(),
    this.platformName = const Value.absent(),
    this.playCount = const Value.absent(),
    this.listenedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HistoryTracksCompanion.insert({
    this.trackMetadata = const Value.absent(),
    required int playedAt,
    required String trackId,
    required String name,
    required String artist,
    required String album,
    required String coverUrl,
    required int durationMs,
    required String hash,
    required String albumId,
    required String mixSongId,
    required String quality,
    required bool isVip,
    this.platformName = const Value.absent(),
    this.playCount = const Value.absent(),
    this.listenedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : playedAt = Value(playedAt),
       trackId = Value(trackId),
       name = Value(name),
       artist = Value(artist),
       album = Value(album),
       coverUrl = Value(coverUrl),
       durationMs = Value(durationMs),
       hash = Value(hash),
       albumId = Value(albumId),
       mixSongId = Value(mixSongId),
       quality = Value(quality),
       isVip = Value(isVip);
  static Insertable<HistoryTrack> custom({
    Expression<String>? trackMetadata,
    Expression<int>? playedAt,
    Expression<String>? trackId,
    Expression<String>? name,
    Expression<String>? artist,
    Expression<String>? album,
    Expression<String>? coverUrl,
    Expression<int>? durationMs,
    Expression<String>? hash,
    Expression<String>? albumId,
    Expression<String>? mixSongId,
    Expression<String>? quality,
    Expression<bool>? isVip,
    Expression<String>? platformName,
    Expression<int>? playCount,
    Expression<int>? listenedMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (trackMetadata != null) 'track_metadata': trackMetadata,
      if (playedAt != null) 'played_at': playedAt,
      if (trackId != null) 'track_id': trackId,
      if (name != null) 'name': name,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (durationMs != null) 'duration_ms': durationMs,
      if (hash != null) 'hash': hash,
      if (albumId != null) 'album_id': albumId,
      if (mixSongId != null) 'mix_song_id': mixSongId,
      if (quality != null) 'quality': quality,
      if (isVip != null) 'is_vip': isVip,
      if (platformName != null) 'platform_name': platformName,
      if (playCount != null) 'play_count': playCount,
      if (listenedMs != null) 'listened_ms': listenedMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HistoryTracksCompanion copyWith({
    Value<String>? trackMetadata,
    Value<int>? playedAt,
    Value<String>? trackId,
    Value<String>? name,
    Value<String>? artist,
    Value<String>? album,
    Value<String>? coverUrl,
    Value<int>? durationMs,
    Value<String>? hash,
    Value<String>? albumId,
    Value<String>? mixSongId,
    Value<String>? quality,
    Value<bool>? isVip,
    Value<String>? platformName,
    Value<int>? playCount,
    Value<int>? listenedMs,
    Value<int>? rowid,
  }) {
    return HistoryTracksCompanion(
      trackMetadata: trackMetadata ?? this.trackMetadata,
      playedAt: playedAt ?? this.playedAt,
      trackId: trackId ?? this.trackId,
      name: name ?? this.name,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      coverUrl: coverUrl ?? this.coverUrl,
      durationMs: durationMs ?? this.durationMs,
      hash: hash ?? this.hash,
      albumId: albumId ?? this.albumId,
      mixSongId: mixSongId ?? this.mixSongId,
      quality: quality ?? this.quality,
      isVip: isVip ?? this.isVip,
      platformName: platformName ?? this.platformName,
      playCount: playCount ?? this.playCount,
      listenedMs: listenedMs ?? this.listenedMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (trackMetadata.present) {
      map['track_metadata'] = Variable<String>(trackMetadata.value);
    }
    if (playedAt.present) {
      map['played_at'] = Variable<int>(playedAt.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<String>(trackId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (hash.present) {
      map['hash'] = Variable<String>(hash.value);
    }
    if (albumId.present) {
      map['album_id'] = Variable<String>(albumId.value);
    }
    if (mixSongId.present) {
      map['mix_song_id'] = Variable<String>(mixSongId.value);
    }
    if (quality.present) {
      map['quality'] = Variable<String>(quality.value);
    }
    if (isVip.present) {
      map['is_vip'] = Variable<bool>(isVip.value);
    }
    if (platformName.present) {
      map['platform_name'] = Variable<String>(platformName.value);
    }
    if (playCount.present) {
      map['play_count'] = Variable<int>(playCount.value);
    }
    if (listenedMs.present) {
      map['listened_ms'] = Variable<int>(listenedMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HistoryTracksCompanion(')
          ..write('trackMetadata: $trackMetadata, ')
          ..write('playedAt: $playedAt, ')
          ..write('trackId: $trackId, ')
          ..write('name: $name, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('durationMs: $durationMs, ')
          ..write('hash: $hash, ')
          ..write('albumId: $albumId, ')
          ..write('mixSongId: $mixSongId, ')
          ..write('quality: $quality, ')
          ..write('isVip: $isVip, ')
          ..write('platformName: $platformName, ')
          ..write('playCount: $playCount, ')
          ..write('listenedMs: $listenedMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ListenTotalsTable extends ListenTotals
    with TableInfo<$ListenTotalsTable, ListenTotal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ListenTotalsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalMsMeta = const VerificationMeta(
    'totalMs',
  );
  @override
  late final GeneratedColumn<int> totalMs = GeneratedColumn<int>(
    'total_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, totalMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'listen_totals';
  @override
  VerificationContext validateIntegrity(
    Insertable<ListenTotal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('total_ms')) {
      context.handle(
        _totalMsMeta,
        totalMs.isAcceptableOrUnknown(data['total_ms']!, _totalMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ListenTotal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ListenTotal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      totalMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_ms'],
      )!,
    );
  }

  @override
  $ListenTotalsTable createAlias(String alias) {
    return $ListenTotalsTable(attachedDatabase, alias);
  }
}

class ListenTotal extends DataClass implements Insertable<ListenTotal> {
  final int id;
  final int totalMs;
  const ListenTotal({required this.id, required this.totalMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['total_ms'] = Variable<int>(totalMs);
    return map;
  }

  ListenTotalsCompanion toCompanion(bool nullToAbsent) {
    return ListenTotalsCompanion(id: Value(id), totalMs: Value(totalMs));
  }

  factory ListenTotal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ListenTotal(
      id: serializer.fromJson<int>(json['id']),
      totalMs: serializer.fromJson<int>(json['totalMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'totalMs': serializer.toJson<int>(totalMs),
    };
  }

  ListenTotal copyWith({int? id, int? totalMs}) =>
      ListenTotal(id: id ?? this.id, totalMs: totalMs ?? this.totalMs);
  ListenTotal copyWithCompanion(ListenTotalsCompanion data) {
    return ListenTotal(
      id: data.id.present ? data.id.value : this.id,
      totalMs: data.totalMs.present ? data.totalMs.value : this.totalMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ListenTotal(')
          ..write('id: $id, ')
          ..write('totalMs: $totalMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, totalMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListenTotal &&
          other.id == this.id &&
          other.totalMs == this.totalMs);
}

class ListenTotalsCompanion extends UpdateCompanion<ListenTotal> {
  final Value<int> id;
  final Value<int> totalMs;
  const ListenTotalsCompanion({
    this.id = const Value.absent(),
    this.totalMs = const Value.absent(),
  });
  ListenTotalsCompanion.insert({
    this.id = const Value.absent(),
    this.totalMs = const Value.absent(),
  });
  static Insertable<ListenTotal> custom({
    Expression<int>? id,
    Expression<int>? totalMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (totalMs != null) 'total_ms': totalMs,
    });
  }

  ListenTotalsCompanion copyWith({Value<int>? id, Value<int>? totalMs}) {
    return ListenTotalsCompanion(
      id: id ?? this.id,
      totalMs: totalMs ?? this.totalMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (totalMs.present) {
      map['total_ms'] = Variable<int>(totalMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ListenTotalsCompanion(')
          ..write('id: $id, ')
          ..write('totalMs: $totalMs')
          ..write(')'))
        .toString();
  }
}

abstract class _$OvertoneDb extends GeneratedDatabase {
  _$OvertoneDb(QueryExecutor e) : super(e);
  $OvertoneDbManager get managers => $OvertoneDbManager(this);
  late final $QueueTracksTable queueTracks = $QueueTracksTable(this);
  late final $QueueMetaTable queueMeta = $QueueMetaTable(this);
  late final $HistoryTracksTable historyTracks = $HistoryTracksTable(this);
  late final $ListenTotalsTable listenTotals = $ListenTotalsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    queueTracks,
    queueMeta,
    historyTracks,
    listenTotals,
  ];
}

typedef $$QueueTracksTableCreateCompanionBuilder =
    QueueTracksCompanion Function({
      Value<String> trackMetadata,
      Value<int> position,
      required String trackId,
      required String name,
      required String artist,
      required String album,
      required String coverUrl,
      required int durationMs,
      required String hash,
      required String albumId,
      required String mixSongId,
      required String quality,
      required bool isVip,
      Value<String> platformName,
    });
typedef $$QueueTracksTableUpdateCompanionBuilder =
    QueueTracksCompanion Function({
      Value<String> trackMetadata,
      Value<int> position,
      Value<String> trackId,
      Value<String> name,
      Value<String> artist,
      Value<String> album,
      Value<String> coverUrl,
      Value<int> durationMs,
      Value<String> hash,
      Value<String> albumId,
      Value<String> mixSongId,
      Value<String> quality,
      Value<bool> isVip,
      Value<String> platformName,
    });

class $$QueueTracksTableFilterComposer
    extends Composer<_$OvertoneDb, $QueueTracksTable> {
  $$QueueTracksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get trackId => $composableBuilder(
    column: $table.trackId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get albumId => $composableBuilder(
    column: $table.albumId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mixSongId => $composableBuilder(
    column: $table.mixSongId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quality => $composableBuilder(
    column: $table.quality,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isVip => $composableBuilder(
    column: $table.isVip,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnFilters(column),
  );
}

class $$QueueTracksTableOrderingComposer
    extends Composer<_$OvertoneDb, $QueueTracksTable> {
  $$QueueTracksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get trackId => $composableBuilder(
    column: $table.trackId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get albumId => $composableBuilder(
    column: $table.albumId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mixSongId => $composableBuilder(
    column: $table.mixSongId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quality => $composableBuilder(
    column: $table.quality,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isVip => $composableBuilder(
    column: $table.isVip,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$QueueTracksTableAnnotationComposer
    extends Composer<_$OvertoneDb, $QueueTracksTable> {
  $$QueueTracksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => column,
  );

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get trackId =>
      $composableBuilder(column: $table.trackId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumn<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hash =>
      $composableBuilder(column: $table.hash, builder: (column) => column);

  GeneratedColumn<String> get albumId =>
      $composableBuilder(column: $table.albumId, builder: (column) => column);

  GeneratedColumn<String> get mixSongId =>
      $composableBuilder(column: $table.mixSongId, builder: (column) => column);

  GeneratedColumn<String> get quality =>
      $composableBuilder(column: $table.quality, builder: (column) => column);

  GeneratedColumn<bool> get isVip =>
      $composableBuilder(column: $table.isVip, builder: (column) => column);

  GeneratedColumn<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => column,
  );
}

class $$QueueTracksTableTableManager
    extends
        RootTableManager<
          _$OvertoneDb,
          $QueueTracksTable,
          QueueTrack,
          $$QueueTracksTableFilterComposer,
          $$QueueTracksTableOrderingComposer,
          $$QueueTracksTableAnnotationComposer,
          $$QueueTracksTableCreateCompanionBuilder,
          $$QueueTracksTableUpdateCompanionBuilder,
          (
            QueueTrack,
            BaseReferences<_$OvertoneDb, $QueueTracksTable, QueueTrack>,
          ),
          QueueTrack,
          PrefetchHooks Function()
        > {
  $$QueueTracksTableTableManager(_$OvertoneDb db, $QueueTracksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QueueTracksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QueueTracksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QueueTracksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> trackMetadata = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> trackId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> artist = const Value.absent(),
                Value<String> album = const Value.absent(),
                Value<String> coverUrl = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String> hash = const Value.absent(),
                Value<String> albumId = const Value.absent(),
                Value<String> mixSongId = const Value.absent(),
                Value<String> quality = const Value.absent(),
                Value<bool> isVip = const Value.absent(),
                Value<String> platformName = const Value.absent(),
              }) => QueueTracksCompanion(
                trackMetadata: trackMetadata,
                position: position,
                trackId: trackId,
                name: name,
                artist: artist,
                album: album,
                coverUrl: coverUrl,
                durationMs: durationMs,
                hash: hash,
                albumId: albumId,
                mixSongId: mixSongId,
                quality: quality,
                isVip: isVip,
                platformName: platformName,
              ),
          createCompanionCallback:
              ({
                Value<String> trackMetadata = const Value.absent(),
                Value<int> position = const Value.absent(),
                required String trackId,
                required String name,
                required String artist,
                required String album,
                required String coverUrl,
                required int durationMs,
                required String hash,
                required String albumId,
                required String mixSongId,
                required String quality,
                required bool isVip,
                Value<String> platformName = const Value.absent(),
              }) => QueueTracksCompanion.insert(
                trackMetadata: trackMetadata,
                position: position,
                trackId: trackId,
                name: name,
                artist: artist,
                album: album,
                coverUrl: coverUrl,
                durationMs: durationMs,
                hash: hash,
                albumId: albumId,
                mixSongId: mixSongId,
                quality: quality,
                isVip: isVip,
                platformName: platformName,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QueueTracksTable, QueueTrack>(table),
                  BaseReferences<_$OvertoneDb, $QueueTracksTable, QueueTrack>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$QueueTracksTableProcessedTableManager =
    ProcessedTableManager<
      _$OvertoneDb,
      $QueueTracksTable,
      QueueTrack,
      $$QueueTracksTableFilterComposer,
      $$QueueTracksTableOrderingComposer,
      $$QueueTracksTableAnnotationComposer,
      $$QueueTracksTableCreateCompanionBuilder,
      $$QueueTracksTableUpdateCompanionBuilder,
      (QueueTrack, BaseReferences<_$OvertoneDb, $QueueTracksTable, QueueTrack>),
      QueueTrack,
      PrefetchHooks Function()
    >;
typedef $$QueueMetaTableCreateCompanionBuilder =
    QueueMetaCompanion Function({
      Value<int> id,
      required int currentIndex,
      required String mode,
    });
typedef $$QueueMetaTableUpdateCompanionBuilder =
    QueueMetaCompanion Function({
      Value<int> id,
      Value<int> currentIndex,
      Value<String> mode,
    });

class $$QueueMetaTableFilterComposer
    extends Composer<_$OvertoneDb, $QueueMetaTable> {
  $$QueueMetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get currentIndex => $composableBuilder(
    column: $table.currentIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnFilters(column),
  );
}

class $$QueueMetaTableOrderingComposer
    extends Composer<_$OvertoneDb, $QueueMetaTable> {
  $$QueueMetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get currentIndex => $composableBuilder(
    column: $table.currentIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$QueueMetaTableAnnotationComposer
    extends Composer<_$OvertoneDb, $QueueMetaTable> {
  $$QueueMetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get currentIndex => $composableBuilder(
    column: $table.currentIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => column);
}

class $$QueueMetaTableTableManager
    extends
        RootTableManager<
          _$OvertoneDb,
          $QueueMetaTable,
          QueueMetaData,
          $$QueueMetaTableFilterComposer,
          $$QueueMetaTableOrderingComposer,
          $$QueueMetaTableAnnotationComposer,
          $$QueueMetaTableCreateCompanionBuilder,
          $$QueueMetaTableUpdateCompanionBuilder,
          (
            QueueMetaData,
            BaseReferences<_$OvertoneDb, $QueueMetaTable, QueueMetaData>,
          ),
          QueueMetaData,
          PrefetchHooks Function()
        > {
  $$QueueMetaTableTableManager(_$OvertoneDb db, $QueueMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QueueMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QueueMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QueueMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> currentIndex = const Value.absent(),
                Value<String> mode = const Value.absent(),
              }) => QueueMetaCompanion(
                id: id,
                currentIndex: currentIndex,
                mode: mode,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int currentIndex,
                required String mode,
              }) => QueueMetaCompanion.insert(
                id: id,
                currentIndex: currentIndex,
                mode: mode,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QueueMetaTable, QueueMetaData>(table),
                  BaseReferences<_$OvertoneDb, $QueueMetaTable, QueueMetaData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$QueueMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$OvertoneDb,
      $QueueMetaTable,
      QueueMetaData,
      $$QueueMetaTableFilterComposer,
      $$QueueMetaTableOrderingComposer,
      $$QueueMetaTableAnnotationComposer,
      $$QueueMetaTableCreateCompanionBuilder,
      $$QueueMetaTableUpdateCompanionBuilder,
      (
        QueueMetaData,
        BaseReferences<_$OvertoneDb, $QueueMetaTable, QueueMetaData>,
      ),
      QueueMetaData,
      PrefetchHooks Function()
    >;
typedef $$HistoryTracksTableCreateCompanionBuilder =
    HistoryTracksCompanion Function({
      Value<String> trackMetadata,
      required int playedAt,
      required String trackId,
      required String name,
      required String artist,
      required String album,
      required String coverUrl,
      required int durationMs,
      required String hash,
      required String albumId,
      required String mixSongId,
      required String quality,
      required bool isVip,
      Value<String> platformName,
      Value<int> playCount,
      Value<int> listenedMs,
      Value<int> rowid,
    });
typedef $$HistoryTracksTableUpdateCompanionBuilder =
    HistoryTracksCompanion Function({
      Value<String> trackMetadata,
      Value<int> playedAt,
      Value<String> trackId,
      Value<String> name,
      Value<String> artist,
      Value<String> album,
      Value<String> coverUrl,
      Value<int> durationMs,
      Value<String> hash,
      Value<String> albumId,
      Value<String> mixSongId,
      Value<String> quality,
      Value<bool> isVip,
      Value<String> platformName,
      Value<int> playCount,
      Value<int> listenedMs,
      Value<int> rowid,
    });

class $$HistoryTracksTableFilterComposer
    extends Composer<_$OvertoneDb, $HistoryTracksTable> {
  $$HistoryTracksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get playedAt => $composableBuilder(
    column: $table.playedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get trackId => $composableBuilder(
    column: $table.trackId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get albumId => $composableBuilder(
    column: $table.albumId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mixSongId => $composableBuilder(
    column: $table.mixSongId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quality => $composableBuilder(
    column: $table.quality,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isVip => $composableBuilder(
    column: $table.isVip,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get playCount => $composableBuilder(
    column: $table.playCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$HistoryTracksTableOrderingComposer
    extends Composer<_$OvertoneDb, $HistoryTracksTable> {
  $$HistoryTracksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get playedAt => $composableBuilder(
    column: $table.playedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get trackId => $composableBuilder(
    column: $table.trackId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get albumId => $composableBuilder(
    column: $table.albumId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mixSongId => $composableBuilder(
    column: $table.mixSongId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quality => $composableBuilder(
    column: $table.quality,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isVip => $composableBuilder(
    column: $table.isVip,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get playCount => $composableBuilder(
    column: $table.playCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HistoryTracksTableAnnotationComposer
    extends Composer<_$OvertoneDb, $HistoryTracksTable> {
  $$HistoryTracksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get trackMetadata => $composableBuilder(
    column: $table.trackMetadata,
    builder: (column) => column,
  );

  GeneratedColumn<int> get playedAt =>
      $composableBuilder(column: $table.playedAt, builder: (column) => column);

  GeneratedColumn<String> get trackId =>
      $composableBuilder(column: $table.trackId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumn<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hash =>
      $composableBuilder(column: $table.hash, builder: (column) => column);

  GeneratedColumn<String> get albumId =>
      $composableBuilder(column: $table.albumId, builder: (column) => column);

  GeneratedColumn<String> get mixSongId =>
      $composableBuilder(column: $table.mixSongId, builder: (column) => column);

  GeneratedColumn<String> get quality =>
      $composableBuilder(column: $table.quality, builder: (column) => column);

  GeneratedColumn<bool> get isVip =>
      $composableBuilder(column: $table.isVip, builder: (column) => column);

  GeneratedColumn<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get playCount =>
      $composableBuilder(column: $table.playCount, builder: (column) => column);

  GeneratedColumn<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => column,
  );
}

class $$HistoryTracksTableTableManager
    extends
        RootTableManager<
          _$OvertoneDb,
          $HistoryTracksTable,
          HistoryTrack,
          $$HistoryTracksTableFilterComposer,
          $$HistoryTracksTableOrderingComposer,
          $$HistoryTracksTableAnnotationComposer,
          $$HistoryTracksTableCreateCompanionBuilder,
          $$HistoryTracksTableUpdateCompanionBuilder,
          (
            HistoryTrack,
            BaseReferences<_$OvertoneDb, $HistoryTracksTable, HistoryTrack>,
          ),
          HistoryTrack,
          PrefetchHooks Function()
        > {
  $$HistoryTracksTableTableManager(_$OvertoneDb db, $HistoryTracksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HistoryTracksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HistoryTracksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HistoryTracksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> trackMetadata = const Value.absent(),
                Value<int> playedAt = const Value.absent(),
                Value<String> trackId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> artist = const Value.absent(),
                Value<String> album = const Value.absent(),
                Value<String> coverUrl = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String> hash = const Value.absent(),
                Value<String> albumId = const Value.absent(),
                Value<String> mixSongId = const Value.absent(),
                Value<String> quality = const Value.absent(),
                Value<bool> isVip = const Value.absent(),
                Value<String> platformName = const Value.absent(),
                Value<int> playCount = const Value.absent(),
                Value<int> listenedMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HistoryTracksCompanion(
                trackMetadata: trackMetadata,
                playedAt: playedAt,
                trackId: trackId,
                name: name,
                artist: artist,
                album: album,
                coverUrl: coverUrl,
                durationMs: durationMs,
                hash: hash,
                albumId: albumId,
                mixSongId: mixSongId,
                quality: quality,
                isVip: isVip,
                platformName: platformName,
                playCount: playCount,
                listenedMs: listenedMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> trackMetadata = const Value.absent(),
                required int playedAt,
                required String trackId,
                required String name,
                required String artist,
                required String album,
                required String coverUrl,
                required int durationMs,
                required String hash,
                required String albumId,
                required String mixSongId,
                required String quality,
                required bool isVip,
                Value<String> platformName = const Value.absent(),
                Value<int> playCount = const Value.absent(),
                Value<int> listenedMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HistoryTracksCompanion.insert(
                trackMetadata: trackMetadata,
                playedAt: playedAt,
                trackId: trackId,
                name: name,
                artist: artist,
                album: album,
                coverUrl: coverUrl,
                durationMs: durationMs,
                hash: hash,
                albumId: albumId,
                mixSongId: mixSongId,
                quality: quality,
                isVip: isVip,
                platformName: platformName,
                playCount: playCount,
                listenedMs: listenedMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HistoryTracksTable, HistoryTrack>(table),
                  BaseReferences<
                    _$OvertoneDb,
                    $HistoryTracksTable,
                    HistoryTrack
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HistoryTracksTableProcessedTableManager =
    ProcessedTableManager<
      _$OvertoneDb,
      $HistoryTracksTable,
      HistoryTrack,
      $$HistoryTracksTableFilterComposer,
      $$HistoryTracksTableOrderingComposer,
      $$HistoryTracksTableAnnotationComposer,
      $$HistoryTracksTableCreateCompanionBuilder,
      $$HistoryTracksTableUpdateCompanionBuilder,
      (
        HistoryTrack,
        BaseReferences<_$OvertoneDb, $HistoryTracksTable, HistoryTrack>,
      ),
      HistoryTrack,
      PrefetchHooks Function()
    >;
typedef $$ListenTotalsTableCreateCompanionBuilder =
    ListenTotalsCompanion Function({Value<int> id, Value<int> totalMs});
typedef $$ListenTotalsTableUpdateCompanionBuilder =
    ListenTotalsCompanion Function({Value<int> id, Value<int> totalMs});

class $$ListenTotalsTableFilterComposer
    extends Composer<_$OvertoneDb, $ListenTotalsTable> {
  $$ListenTotalsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalMs => $composableBuilder(
    column: $table.totalMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ListenTotalsTableOrderingComposer
    extends Composer<_$OvertoneDb, $ListenTotalsTable> {
  $$ListenTotalsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalMs => $composableBuilder(
    column: $table.totalMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ListenTotalsTableAnnotationComposer
    extends Composer<_$OvertoneDb, $ListenTotalsTable> {
  $$ListenTotalsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get totalMs =>
      $composableBuilder(column: $table.totalMs, builder: (column) => column);
}

class $$ListenTotalsTableTableManager
    extends
        RootTableManager<
          _$OvertoneDb,
          $ListenTotalsTable,
          ListenTotal,
          $$ListenTotalsTableFilterComposer,
          $$ListenTotalsTableOrderingComposer,
          $$ListenTotalsTableAnnotationComposer,
          $$ListenTotalsTableCreateCompanionBuilder,
          $$ListenTotalsTableUpdateCompanionBuilder,
          (
            ListenTotal,
            BaseReferences<_$OvertoneDb, $ListenTotalsTable, ListenTotal>,
          ),
          ListenTotal,
          PrefetchHooks Function()
        > {
  $$ListenTotalsTableTableManager(_$OvertoneDb db, $ListenTotalsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ListenTotalsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ListenTotalsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ListenTotalsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> totalMs = const Value.absent(),
              }) => ListenTotalsCompanion(id: id, totalMs: totalMs),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> totalMs = const Value.absent(),
              }) => ListenTotalsCompanion.insert(id: id, totalMs: totalMs),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ListenTotalsTable, ListenTotal>(table),
                  BaseReferences<_$OvertoneDb, $ListenTotalsTable, ListenTotal>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ListenTotalsTableProcessedTableManager =
    ProcessedTableManager<
      _$OvertoneDb,
      $ListenTotalsTable,
      ListenTotal,
      $$ListenTotalsTableFilterComposer,
      $$ListenTotalsTableOrderingComposer,
      $$ListenTotalsTableAnnotationComposer,
      $$ListenTotalsTableCreateCompanionBuilder,
      $$ListenTotalsTableUpdateCompanionBuilder,
      (
        ListenTotal,
        BaseReferences<_$OvertoneDb, $ListenTotalsTable, ListenTotal>,
      ),
      ListenTotal,
      PrefetchHooks Function()
    >;

class $OvertoneDbManager {
  final _$OvertoneDb _db;
  $OvertoneDbManager(this._db);
  $$QueueTracksTableTableManager get queueTracks =>
      $$QueueTracksTableTableManager(_db, _db.queueTracks);
  $$QueueMetaTableTableManager get queueMeta =>
      $$QueueMetaTableTableManager(_db, _db.queueMeta);
  $$HistoryTracksTableTableManager get historyTracks =>
      $$HistoryTracksTableTableManager(_db, _db.historyTracks);
  $$ListenTotalsTableTableManager get listenTotals =>
      $$ListenTotalsTableTableManager(_db, _db.listenTotals);
}
