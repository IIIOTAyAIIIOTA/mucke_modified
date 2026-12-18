import '../repositories/audio_player_repository.dart';

class SeekToNext {
  SeekToNext(this._audioPlayerRepository);

  final AudioPlayerRepository _audioPlayerRepository;

  Future<bool> call() async {
    final hasNext = await _audioPlayerRepository.seekToNext();
    if (hasNext) {
      await _audioPlayerRepository.play();
    }
    return hasNext;
  }
}
