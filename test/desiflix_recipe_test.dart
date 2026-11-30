import 'package:test/test.dart';

import 'support.dart';

// desiflix: a Stremio stream request answers a list of direct MKV links. Every
// file is kept and carries lang hi (the addon is Hindi-focused). The title says
// Hindi only when the file's own title or name does; Dual or Multi is shown
// as it is.

const _host = 'https://fyvio.example/dl/';

Map<String, dynamic> _file(String title, String url, String filename) => {
      'name': 'DesiFlix',
      'title': title,
      'url': url,
      'behaviorHints': {'filename': filename},
    };

Handler _network(List<Map<String, dynamic>> streams, [List<Uri>? seen]) =>
    (Seen r) {
      seen?.add(r.url);
      return okJson({'streams': streams});
    };

void main() {
  test('keeps every file, all lang hi, and titles only what the file says',
      () async {
    final seen = <Uri>[];
    final result = await run(
      'desiflix',
      _network([
        _file('1080p FHD • 2.1GB • Server 1', '${_host}a/Film.mkv',
            'Film (1999) 1080p BluRay x265 [Org Hind.mkv'),
        _file('720p HD • 1GB • Server 2\nAudio: Hindi', '${_host}b/Film.mkv',
            'Film.720p.x264.mkv'),
        _file('480p SD • 300MB • Server 3', '${_host}c/Film.mkv',
            'Film.480p.English.mkv'),
        _file('Unknown • 600MB • Server 4', '${_host}d/Film.mkv',
            'Film.360p.Hindi.mkv'),
        _file('1080p FHD • 2GB • Server 5', '${_host}e/Left.Behind.mkv',
            'Left.Behind.1080p.mkv'),
        _file('1080p FHD • 2GB • Server 6', '${_host}f/Film.mkv',
            'The.Body.S01E01.1080p.NF.WEB-DL.DUAL.DDP5.1.mkv'),
        _file('720p HD • 1GB • Server 7', '${_host}g/Film.mkv',
            'Film 720p Multi Audio.mkv'),
        _file('480p SD • 1GB • Server 8', '${_host}h/Film.mkv',
            'Film.480p.DUAL_AUDIO.HIN-ENG.mkv'),
      ], seen),
      const {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'},
    );

    expect(result.error, isNull);
    expect(seen.single.path, '/stream/movie/tt0133093.json');
    expect(
      result.streams
          .map((s) => '${s.title}|${s.lang}|${s.height}|${s.url}')
          .toList(),
      [
        'DesiFlix Hindi|hi|1080|${_host}a/Film.mkv',
        'DesiFlix Hindi|hi|720|${_host}b/Film.mkv',
        'DesiFlix|hi|480|${_host}c/Film.mkv',
        'DesiFlix Hindi|hi|360|${_host}d/Film.mkv',
        'DesiFlix|hi|1080|${_host}e/Left.Behind.mkv',
        'DesiFlix Dual audio|hi|1080|${_host}f/Film.mkv',
        'DesiFlix Multi audio|hi|720|${_host}g/Film.mkv',
        'DesiFlix Hindi|hi|480|${_host}h/Film.mkv',
      ],
    );
    expect(result.streams.first.format, 'mp4');
    expect(result.streams.first.headers, isEmpty);
  });

  test('an episode request uses the series path with the full id', () async {
    final seen = <Uri>[];
    final result = await run(
      'desiflix',
      _network([
        _file('720p HD • 600MB • Server 2', '${_host}f/Show.mkv',
            'Show.S01E01.720p.Hindi.mkv'),
      ], seen),
      const {'type': 'series', 'id': 'tt0944947:1:1', 'tmdb': '1399'},
    );

    expect(seen.single.path, '/stream/series/tt0944947:1:1.json');
    expect(result.streams.map((s) => s.url), ['${_host}f/Show.mkv']);
  });

  test('a title with only English files still gives them, as hi', () async {
    final result = await run(
      'desiflix',
      _network([
        _file('720p HD • 1GB • Server 1', '${_host}g/Film.mkv',
            'Film.720p.English.mkv'),
      ]),
      const {'type': 'movie', 'id': 'tt0133093'},
    );

    expect(result.streams.map((s) => '${s.title}|${s.lang}'), ['DesiFlix|hi']);
  });

  test('an imdb id is required and a failing addon is an error', () async {
    final noId = await run('desiflix', _network([]), const {
      'type': 'movie',
      'id': '603',
    });
    expect(noId.error, isNotNull);

    final down = await run('desiflix', (Seen r) => status(502), const {
      'type': 'movie',
      'id': 'tt0133093',
    });
    expect(down.error, isNotNull);
    expect(down.streams, isEmpty);
  });
}
