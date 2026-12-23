import '../domain/media_models.dart';
import 'native_channel_bridge.dart';

/// Live YouTube repository contract backed exclusively by native Kotlin
/// NewPipeExtractor v0.27.2 (no fake offline suggestions or silent mocks).
abstract interface class MediaRepository {
  Future<List<MediaItem>> fetchDiscovery({ContentType? filter});
  Future<List<MediaItem>> searchYoutube(String query, {ContentType? filter});
  Future<List<ChannelItem>> searchChannels(String query);
  Future<ChannelPageData> fetchChannelVideos(String channelUrl);
  Future<MediaItem> fetchVideoItem(String videoUrlOrId);
  Future<ImportedPlaylist> importPlaylist(String urlOrId);
  Future<ResolvedMediaStreams> resolveStreams(MediaItem item);
  Future<NativeEngineInfo> getEngineInfo();
}

class NativeMediaRepository implements MediaRepository {
  NativeMediaRepository(this._bridge);

  final NativeChannelBridge _bridge;

  @override
  Future<NativeEngineInfo> getEngineInfo() => _bridge.getEngineInfo();

  @override
  Future<List<MediaItem>> fetchDiscovery({ContentType? filter}) =>
      _bridge.fetchDiscovery(contentType: filter);

  @override
  Future<List<MediaItem>> searchYoutube(
    String query, {
    ContentType? filter,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final results = await _bridge.searchYoutube(
      query: trimmed,
      contentType: filter,
    );
    if (filter == null) return results;
    final filtered = results
        .where((item) => item.contentType == filter)
        .toList(growable: false);
    return filtered.isNotEmpty ? filtered : results;
  }

  @override
  Future<List<ChannelItem>> searchChannels(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    return _bridge.searchChannels(trimmed);
  }

  @override
  Future<ChannelPageData> fetchChannelVideos(String channelUrl) =>
      _bridge.fetchChannelVideos(channelUrl);

  @override
  Future<MediaItem> fetchVideoItem(String videoUrlOrId) =>
      _bridge.fetchVideoItem(videoUrlOrId);

  @override
  Future<ImportedPlaylist> importPlaylist(String urlOrId) =>
      _bridge.importPlaylist(urlOrId);

  @override
  Future<ResolvedMediaStreams> resolveStreams(MediaItem item) =>
      _bridge.resolveStreams(item.id);
}
