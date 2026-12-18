import 'package:audio_service/audio_service.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';

import '../../constants.dart';
import '../../domain/entities/playable.dart';
import '../../domain/entities/playback_event.dart';
import '../../domain/entities/shuffle_mode.dart';
import '../../domain/repositories/localization_repository.dart';
import '../../domain/repositories/music_data_repository.dart';
import '../../domain/repositories/platform_integration_repository.dart';
import '../models/playback_event_model.dart';
import '../models/song_model.dart';
import 'platform_integration_data_source.dart';

const _customActionToggleLike = 'toggle_like';
const _customActionDislike = 'dislike';

final _likeOffCtrl = MediaControl.custom(
  androidIcon: 'drawable/favorite_0',
  label: 'Like',
  name: _customActionToggleLike,
);
final _likeOnCtrl = MediaControl.custom(
  androidIcon: 'drawable/favorite_3',
  label: 'Unlike',
  name: _customActionToggleLike,
);
final _dislikeCtrl = MediaControl.custom(
  androidIcon: 'drawable/thumb_down',
  label: 'Dislike',
  name: _customActionDislike,
);

const _systemActions = <MediaAction>{
  MediaAction.seek,
  MediaAction.play,
  MediaAction.pause,
  MediaAction.playPause,
  MediaAction.skipToPrevious,
  MediaAction.skipToNext,
};

List<MediaControl> _buildControls({
  required bool playing,
  required bool isLiked,
}) =>
    [
      isLiked ? _likeOnCtrl : _likeOffCtrl,
      prevCtrl,
      playing ? pauseCtrl : playCtrl,
      nextCtrl,
      _dislikeCtrl,
    ];

const playCtrl = MediaControl(
  androidIcon: 'drawable/play',
  label: 'Play',
  action: MediaAction.play,
);
const pauseCtrl = MediaControl(
  androidIcon: 'drawable/pause',
  label: 'Pause',
  action: MediaAction.pause,
);
const nextCtrl = MediaControl(
  androidIcon: 'drawable/skip_next',
  label: 'Next',
  action: MediaAction.skipToNext,
);
const prevCtrl = MediaControl(
  androidIcon: 'drawable/skip_prev',
  label: 'Previous',
  action: MediaAction.skipToPrevious,
);

class PlatformIntegrationDataSourceImpl extends BaseAudioHandler
    implements PlatformIntegrationDataSource {
  PlatformIntegrationDataSourceImpl(
      this._musicDataInfoRepository, this._localizationRepository) {
    _log.info('constructed');
  }

  static const String _rootMediaId = 'root';
  static const String _allSongsMediaId = 'all_songs';
  static const String _allSongsPlayPrefix = 'all_songs_play:';
  static const String _smartListsMediaId = 'smart_lists';
  static const String _smartListPrefix = 'smart_list:';
  static const String _smartListSongPrefix = 'smart_list_song:';
  static const String _smartListPlayPrefix = 'smart_list_play:';
  static const String _playlistPrefix = 'playlist:';
  static const String _playlistPlayPrefix = 'playlist_play:';
  static const String _playlistSongPrefix = 'playlist_song:';

  final LocalizationRepository _localizationRepository;
  final MusicDataInfoRepository _musicDataInfoRepository;

  static final _log = Logger('PlatformIntegrationDataSourceImpl');

  final BehaviorSubject<PlatformIntegrationEvent> _eventSubject =
      BehaviorSubject();
  bool _isStopping = false;

  static Uri _shuffleModeArtUri(ShuffleMode? shuffleMode) {
    switch (shuffleMode) {
      case ShuffleMode.none:
        return Uri.parse(
            'android.resource://$PACKAGE_NAME/drawable/shuffle_none');
      case ShuffleMode.plus:
        return Uri.parse(
            'android.resource://$PACKAGE_NAME/drawable/shuffle_heart');
      case ShuffleMode.standard:
        return Uri.parse('android.resource://$PACKAGE_NAME/drawable/shuffle');
      default:
        return Uri.parse(
            'android.resource://$PACKAGE_NAME/drawable/play_arrow');
    }
  }

  String _playlistShuffleModeTitle(ShuffleMode? shuffleMode) {
    switch (shuffleMode) {
      case ShuffleMode.none:
        return _localizationRepository.current.playlistNormalMode;
      case ShuffleMode.standard:
        return _localizationRepository.current.playlistShuffleMode;
      case ShuffleMode.plus:
        return _localizationRepository.current.playlistFavShuffleMode;
      case null:
        return _localizationRepository.current.playlistNormalMode;
    }
  }

  // BaseAudioHandler interface

  @override
  Future<void> play() async {
    _log.fine('play');
    _isStopping = false;
    _eventSubject
        .add(PlatformIntegrationEvent(type: PlatformIntegrationEventType.play));
  }

  @override
  Future<void> pause() async {
    _log.fine('pause');
    _eventSubject.add(
        PlatformIntegrationEvent(type: PlatformIntegrationEventType.pause));
  }

  @override
  Future<void> stop() async {
    _log.fine('stop');
    _isStopping = true;
    _eventSubject
        .add(PlatformIntegrationEvent(type: PlatformIntegrationEventType.stop));
    playbackState.add(playbackState.value.copyWith(
      playing: false,
      processingState: AudioProcessingState.idle,
    ));
    await super.stop();
  }

  @override
  Future<void> onTaskRemoved() async {
    _log.fine('onTaskRemoved -> stop');
    await stop();
  }

  @override
  Future<void> skipToNext() async {
    _log.fine('skipToNext');
    _eventSubject.add(
        PlatformIntegrationEvent(type: PlatformIntegrationEventType.skipNext));
  }

  @override
  Future<void> skipToPrevious() async {
    _log.fine('skipToPrevious');
    _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.skipPrevious));
  }

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    if (parentMediaId == _allSongsMediaId) {
      final songs = await _musicDataInfoRepository.songsStream.first;
      final playAction = MediaItem(
        id: _allSongsPlayPrefix,
        title: _playlistShuffleModeTitle(ShuffleMode.plus),
        playable: true,
        duration: const Duration(milliseconds: 1),
        artUri: _shuffleModeArtUri(ShuffleMode.plus),
      );

      final songItems = songs
          .take(10)
          .map((song) => (song as SongModel).toMediaItem())
          .toList();
      return [playAction, ...songItems];
    }

    if (parentMediaId == _smartListsMediaId) {
      final smartLists = await _musicDataInfoRepository.smartListsStream.first;
      final playlists = await _musicDataInfoRepository.playlistsStream.first;

      final smartListItems = smartLists.map(
        (smartList) => MediaItem(
          id: '$_smartListPrefix${smartList.id}',
          title: smartList.name,
          playable: false,
        ),
      );

      final playlistItems = playlists.map(
        (playlist) => MediaItem(
          id: '$_playlistPrefix${playlist.id}',
          title: playlist.name,
          playable: false,
        ),
      );

      return [...smartListItems, ...playlistItems]..sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
    }

    if (parentMediaId.startsWith(_smartListPrefix)) {
      final smartListId =
          int.tryParse(parentMediaId.substring(_smartListPrefix.length));
      if (smartListId == null) return const [];

      final smartList =
          await _musicDataInfoRepository.getSmartListStream(smartListId).first;
      final songs = await _musicDataInfoRepository
          .getSmartListSongStream(smartList)
          .first;

      final playAction = MediaItem(
        id: '$_smartListPlayPrefix$smartListId',
        title: _playlistShuffleModeTitle(smartList.shuffleMode),
        playable: true,
        duration: const Duration(milliseconds: 1),
        artUri: _shuffleModeArtUri(smartList.shuffleMode),
      );

      final songItems = songs.map((song) {
        final songModel = song as SongModel;
        return songModel.toMediaItem().copyWith(
              id: '$_smartListSongPrefix$smartListId:${Uri.encodeComponent(songModel.path)}',
            );
      }).toList();

      return [playAction, ...songItems];
    }

    if (parentMediaId.startsWith(_playlistPrefix)) {
      final playlistId =
          int.tryParse(parentMediaId.substring(_playlistPrefix.length));
      if (playlistId == null) return const [];

      final playlist =
          await _musicDataInfoRepository.getPlaylistStream(playlistId).first;
      final songs =
          await _musicDataInfoRepository.getPlaylistSongStream(playlist).first;

      final playAction = MediaItem(
        id: '$_playlistPlayPrefix$playlistId',
        title: _playlistShuffleModeTitle(playlist.shuffleMode),
        playable: true,
        duration: const Duration(milliseconds: 1),
        artUri: _shuffleModeArtUri(playlist.shuffleMode),
      );

      final songItems = songs.map((song) {
        final songModel = song as SongModel;
        return songModel.toMediaItem().copyWith(
              id: '$_playlistSongPrefix$playlistId:${Uri.encodeComponent(songModel.path)}',
            );
      }).toList();

      return [playAction, ...songItems];
    }

    return [
      MediaItem(
        id: _smartListsMediaId,
        title: _localizationRepository.current.playlists,
        playable: false,
      ),
      MediaItem(
        id: _allSongsMediaId,
        title: _localizationRepository.current.allSongs,
        playable: false,
      ),
    ];
  }

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    if (mediaId == _allSongsMediaId) {
      return MediaItem(
        id: _allSongsMediaId,
        title: _localizationRepository.current.allSongs,
        playable: false,
      );
    }

    if (mediaId == _allSongsPlayPrefix) {
      return MediaItem(
        id: mediaId,
        title: _playlistShuffleModeTitle(ShuffleMode.plus),
        playable: true,
        duration: const Duration(milliseconds: 1),
        artUri: _shuffleModeArtUri(ShuffleMode.plus),
      );
    }

    if (mediaId == _rootMediaId) {
      return const MediaItem(
        id: _rootMediaId,
        title: 'mucke',
        playable: false,
      );
    }

    if (mediaId == _smartListsMediaId) {
      return MediaItem(
        id: _smartListsMediaId,
        title: _localizationRepository.current.playlists,
        playable: false,
      );
    }

    if (mediaId.startsWith(_smartListPlayPrefix)) {
      final smartListId =
          int.tryParse(mediaId.substring(_smartListPlayPrefix.length));
      if (smartListId == null) return null;

      try {
        final smartList = await _musicDataInfoRepository
            .getSmartListStream(smartListId)
            .first;
        return MediaItem(
          id: mediaId,
          title: _playlistShuffleModeTitle(smartList.shuffleMode),
          duration: const Duration(milliseconds: 1),
          playable: true,
          artUri: _shuffleModeArtUri(smartList.shuffleMode),
        );
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_playlistPlayPrefix)) {
      final playlistId =
          int.tryParse(mediaId.substring(_playlistPlayPrefix.length));
      if (playlistId == null) return null;

      try {
        final playlist =
            await _musicDataInfoRepository.getPlaylistStream(playlistId).first;
        return MediaItem(
          id: mediaId,
          title: _playlistShuffleModeTitle(playlist.shuffleMode),
          duration: const Duration(milliseconds: 1),
          playable: true,
          artUri: _shuffleModeArtUri(playlist.shuffleMode),
        );
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_smartListSongPrefix)) {
      final metadata = _parseSmartListSongMediaId(mediaId);
      if (metadata == null) return null;

      try {
        final song =
            await _musicDataInfoRepository.getSongByPath(metadata.songPath);
        return (song as SongModel).toMediaItem().copyWith(id: mediaId);
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_smartListPrefix)) {
      final smartListId =
          int.tryParse(mediaId.substring(_smartListPrefix.length));
      if (smartListId == null) return null;

      try {
        final smartList = await _musicDataInfoRepository
            .getSmartListStream(smartListId)
            .first;
        return MediaItem(
          id: mediaId,
          title: smartList.name,
          playable: false,
        );
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_playlistPrefix)) {
      final playlistId =
          int.tryParse(mediaId.substring(_playlistPrefix.length));
      if (playlistId == null) return null;

      try {
        final playlist =
            await _musicDataInfoRepository.getPlaylistStream(playlistId).first;
        return MediaItem(
          id: mediaId,
          title: playlist.name,
          playable: false,
        );
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_smartListSongPrefix)) {
      final metadata = _parseSmartListSongMediaId(mediaId);
      if (metadata == null) return null;

      try {
        final song =
            await _musicDataInfoRepository.getSongByPath(metadata.songPath);
        return (song as SongModel).toMediaItem().copyWith(id: mediaId);
      } catch (_) {
        return null;
      }
    }

    if (mediaId.startsWith(_playlistSongPrefix)) {
      final metadata = _parsePlaylistSongMediaId(mediaId);
      if (metadata == null) return null;

      try {
        final song =
            await _musicDataInfoRepository.getSongByPath(metadata.songPath);
        return (song as SongModel).toMediaItem().copyWith(id: mediaId);
      } catch (_) {
        return null;
      }
    }

    try {
      final song = await _musicDataInfoRepository.getSongByPath(mediaId);
      return (song as SongModel).toMediaItem();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    if (mediaId == _allSongsMediaId ||
        mediaId == _smartListsMediaId ||
        mediaId == _rootMediaId) {
      return;
    }

    if (mediaId == _allSongsPlayPrefix) {
      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.playAllSongs,
      ));
      return;
    }

    if (mediaId.startsWith(_smartListPlayPrefix)) {
      final smartListId =
          int.tryParse(mediaId.substring(_smartListPlayPrefix.length));
      if (smartListId == null) return;

      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.playSmartList,
        payload: {'smartListId': smartListId},
      ));
      return;
    }

    if (mediaId.startsWith(_playlistPlayPrefix)) {
      final playlistId =
          int.tryParse(mediaId.substring(_playlistPlayPrefix.length));
      if (playlistId == null) return;

      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.playPlaylist,
        payload: {'playlistId': playlistId},
      ));
      return;
    }

    final smartListSongMetadata = _parseSmartListSongMediaId(mediaId);
    if (smartListSongMetadata != null) {
      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.playMediaId,
        payload: {
          'mediaId': smartListSongMetadata.songPath,
          'playableId': smartListSongMetadata.smartListId,
          'playableType': PlayableType.smartlist.toString(),
        },
      ));
      return;
    }

    final playlistSongMetadata = _parsePlaylistSongMediaId(mediaId);
    if (playlistSongMetadata != null) {
      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.playMediaId,
        payload: {
          'mediaId': playlistSongMetadata.songPath,
          'playableId': playlistSongMetadata.playlistId,
          'playableType': PlayableType.playlist.toString(),
        },
      ));
      return;
    }

    _eventSubject.add(PlatformIntegrationEvent(
      type: PlatformIntegrationEventType.playMediaId,
      payload: {
        'mediaId': mediaId,
        'playableType': PlayableType.all.toString()
      },
    ));
  }

  _SmartListSongMediaId? _parseSmartListSongMediaId(String mediaId) {
    if (!mediaId.startsWith(_smartListSongPrefix)) return null;

    final idPayload = mediaId.substring(_smartListSongPrefix.length);
    final separator = idPayload.indexOf(':');
    if (separator <= 0) return null;

    final playlistIdString = idPayload.substring(0, separator);
    final encodedPath = idPayload.substring(separator + 1);

    final playlistId = int.tryParse(playlistIdString);
    if (playlistId == null || encodedPath.isEmpty) return null;

    return _SmartListSongMediaId(
      smartListId: playlistId,
      songPath: Uri.decodeComponent(encodedPath),
    );
  }

  _PlaylistSongMediaId? _parsePlaylistSongMediaId(String mediaId) {
    if (!mediaId.startsWith(_playlistSongPrefix)) return null;

    final idPayload = mediaId.substring(_playlistSongPrefix.length);
    final separator = idPayload.indexOf(':');
    if (separator <= 0) return null;

    final playlistIdString = idPayload.substring(0, separator);
    final encodedPath = idPayload.substring(separator + 1);

    final playlistId = int.tryParse(playlistIdString);
    if (playlistId == null || encodedPath.isEmpty) return null;

    return _PlaylistSongMediaId(
      playlistId: playlistId,
      songPath: Uri.decodeComponent(encodedPath),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    _log.fine('skipToPrevious');
    _eventSubject.add(PlatformIntegrationEvent(
      type: PlatformIntegrationEventType.seek,
      payload: {'position': position},
    ));
  }

  @override
  Future<void> rewind() async {
    _log.fine('rewind -> like');
    _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.like,
        payload: {'path': mediaItem.value?.id}));
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    _log.fine('customAction: $name');
    if (name == _customActionToggleLike) {
      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.like,
        payload: {'path': mediaItem.value?.id},
      ));
    } else if (name == _customActionDislike) {
      _eventSubject.add(PlatformIntegrationEvent(
        type: PlatformIntegrationEventType.dislike,
        payload: {'path': mediaItem.value?.id},
      ));
    }
  }

  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    _log.fine(button.toString());

    switch (button) {
      case MediaButton.media:
        if (!playbackState.value.playing) {
          await play();
        } else {
          await pause();
        }
        break;
      case MediaButton.next:
        await skipToNext();
        break;
      case MediaButton.previous:
        await skipToPrevious();
        break;
    }
  }

  // PlatformIntegrationDataSource interface

  @override
  Stream<PlatformIntegrationEvent> get eventStream => _eventSubject.stream;

  @override
  Future<void> handlePlaybackEvent(PlaybackEventModel pe) async {
    if (_isStopping) {
      if (pe.playing) {
        _isStopping = false;
      } else {
        return;
      }
    }
    final mi = mediaItem.value;
    final int likeCount = (mi?.extras?['likeCount'] as int?) ?? 0;
    final bool isLiked = likeCount > 0;

    if (pe.processingState == ProcessingState.ready) {
      final timeDelta = pe.playing
          ? DateTime.now().difference(pe.updateTime)
          : Duration.zero;
      playbackState.add(playbackState.value.copyWith(
        controls: _buildControls(playing: pe.playing, isLiked: isLiked),
        systemActions: _systemActions,
        playing: pe.playing,
        speed: 1.0,
        processingState: AudioProcessingState.ready,
        updatePosition: pe.updatePosition + timeDelta,
        androidCompactActionIndices: const [1, 2, 3],
      ));
    } else if (pe.processingState == ProcessingState.completed) {
      playbackState.add(playbackState.value.copyWith(
        controls: _buildControls(playing: false, isLiked: isLiked),
        systemActions: _systemActions,
        processingState: AudioProcessingState.ready,
        updatePosition: pe.updatePosition,
        playing: false,
        speed: 1.0,
        androidCompactActionIndices: const [1, 2, 3],
      ));
    } else if (pe.processingState == ProcessingState.none) {
      if (mediaItem.value == null) {
        await stop();
      }
    } else {
      _log.fine(pe.processingState.toString());
    }
  }

  @override
  Future<void> setCurrentSong(SongModel? songModel) async {
    if (_isStopping) return;
    final mediaItemValue = songModel == null ? null : songModel.toMediaItem();
    mediaItem.add(mediaItemValue);

    if (songModel != null) {
      final state = playbackState.value;
      final timeDelta = state.playing
          ? DateTime.now().difference(state.updateTime)
          : Duration.zero;

      playbackState.add(state.copyWith(
        controls: _buildControls(
          playing: state.playing,
          isLiked: songModel.likeCount > 0,
        ),
        systemActions: _systemActions,
        speed: 1.0,
        updatePosition: state.updatePosition + timeDelta,
        androidCompactActionIndices: const [1, 2, 3],
      ));
    }
  }
}

class _SmartListSongMediaId {
  const _SmartListSongMediaId(
      {required this.smartListId, required this.songPath});

  final int smartListId;
  final String songPath;
}

class _PlaylistSongMediaId {
  const _PlaylistSongMediaId(
      {required this.playlistId, required this.songPath});

  final int playlistId;
  final String songPath;
}
