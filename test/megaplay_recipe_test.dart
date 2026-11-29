import 'dart:convert';

import 'package:test/test.dart';

import 'support.dart';

// megaplay: the IMDb id is mapped to MyAnimeList rows by ARM. Per row and
// voice the player page gives a content id, getSources gives a sealed reply,
// and enc-dec.app opens it into a master playlist.

const _arm = [
  {'myanimelist': 100, 'thetvdb-season': 1, 'media': 'TV'},
  {'myanimelist': 101, 'thetvdb-season': 2, 'media': 'TV'},
  {'myanimelist': 102, 'thetvdb-season': 2, 'media': 'TV'},
  {'myanimelist': 200, 'thetvdb-season': null, 'media': 'MOVIE'},
  {'myanimelist': 300, 'thetvdb-season': 0, 'media': 'OVA'},
];

Handler _network({
  List<Map<String, Object?>> rows = _arm,
  Set<String> noEpisode = const {},
  List<Seen>? seen,
}) {
  return (Seen r) {
    seen?.add(r);
    if (r.url.host == 'arm.haglund.dev') return okJson(rows);
    if (r.url.path.startsWith('/stream/mal/')) {
      final key = r.url.path.replaceFirst('/stream/mal/', '');
      if (noEpisode.contains(key.split('/').first)) {
        return ok('<title>Error - MegaPlay</title>');
      }
      // A numeric content id that tells the row, the episode and the voice.
      final parts = key.split('/');
      final voice = parts[2] == 'sub' ? 1 : 2;
      return ok('<title>File ${parts[0]}${parts[1]}$voice - MegaPlay</title>');
    }
    if (r.url.path == '/stream/getSources') {
      final id = r.url.queryParameters['id']!;
      return okJson({
        'enc': 'enc-$id',
        'tracks': [
          {
            'file': 'https://subs.example/$id/eng.vtt',
            'label': 'English',
            'kind': 'captions',
          },
          {
            'file': 'https://subs.example/$id/pt.vtt',
            'label': 'Portuguese (- Portuguese(Brazil))',
            'kind': 'captions',
          },
          {'file': 'https://thumbs.example/$id.vtt', 'kind': 'thumbnails'},
        ],
      });
    }
    if (r.url.path == '/api/dec-megaplay') {
      final text = r.json['text'] as String;
      return okJson({
        'status': 200,
        'result': {'file': 'https://cdn.example/$text/master.m3u8?token=x'},
      });
    }
    return status(404);
  };
}

void main() {
  test('an episode gives the sub and the dub with headers and subtitles',
      () async {
    final seen = <Seen>[];
    final result = await run(
      'megaplay',
      _network(seen: seen),
      const {'type': 'series', 'id': 'tt1:1:3', 'tmdb': '1'},
    );

    expect(result.error, isNull);
    expect(
      result.streams.map((s) => '${s.title}:${s.lang}:${s.url}').toList(),
      [
        'Megaplay Sub:original:https://cdn.example/enc-10031/master.m3u8?token=x',
        'Megaplay Dub:en:https://cdn.example/enc-10032/master.m3u8?token=x',
      ],
    );
    final first = result.streams.first;
    expect(first.format, 'hls');
    expect(first.height, isNull);
    expect(first.headers['Referer'], 'https://megaplay.buzz/');
    expect(first.headers['User-Agent'], contains('Chrome/'));

    // Subtitles only, the thumbnail track is left out; a plain language name
    // becomes its code and a variant keeps its full label.
    expect(result.subtitles.map((s) => s.lang), [
      'en',
      'Portuguese (- Portuguese(Brazil))',
      'en',
      'Portuguese (- Portuguese(Brazil))'
    ]);
    expect(result.subtitles.first.headers['Referer'], 'https://megaplay.buzz/');

    final arm = seen.firstWhere((r) => r.url.host == 'arm.haglund.dev');
    expect(arm.url.queryParameters['id'], 'tt1');
    final page = seen.firstWhere((r) => r.url.path.startsWith('/stream/mal/'));
    expect(page.headers['Referer'], 'https://megaplay.buzz/');
    final ajax = seen.firstWhere((r) => r.url.path == '/stream/getSources');
    expect(ajax.headers['X-Requested-With'], 'XMLHttpRequest');
    expect(ajax.url.queryParameters['platform'], 'OTHER');
  });

  test('the season picks the row and an error page moves to the next row',
      () async {
    final result = await run(
      'megaplay',
      _network(noEpisode: {'101'}),
      const {'type': 'series', 'id': 'tt1:2:1', 'tmdb': '1'},
    );

    expect(result.streams.map((s) => s.url), [
      'https://cdn.example/enc-10211/master.m3u8?token=x',
      'https://cdn.example/enc-10212/master.m3u8?token=x',
    ]);
  });

  test('a movie uses the movie row and episode 1', () async {
    final result = await run(
      'megaplay',
      _network(),
      const {'type': 'movie', 'id': 'tt5311514', 'tmdb': '372058'},
    );

    expect(result.streams.map((s) => s.url), [
      'https://cdn.example/enc-20011/master.m3u8?token=x',
      'https://cdn.example/enc-20012/master.m3u8?token=x',
    ]);
  });

  test('a title ARM does not know is an empty result, not an error', () async {
    final movie = await run('megaplay', _network(rows: const []), const {
      'type': 'movie',
      'id': 'tt0133093',
      'tmdb': '603',
    });
    expect(movie.error, isNull);
    expect(movie.streams, isEmpty);

    final series = await run('megaplay', _network(rows: const []), const {
      'type': 'series',
      'id': 'tt0944947:1:1',
      'tmdb': '1399',
    });
    expect(series.error, isNull);
    expect(series.streams, isEmpty);
  });

  test('a season with no row, and the specials, give nothing', () async {
    final noRow = await run('megaplay', _network(), const {
      'type': 'series',
      'id': 'tt1:7:1',
    });
    expect(noRow.streams, isEmpty);

    final seen = <Seen>[];
    final specials = await run('megaplay', _network(seen: seen), const {
      'type': 'series',
      'id': 'tt1:0:1',
    });
    expect(specials.streams, isEmpty);
    expect(specials.error, isNotNull);
    expect(seen, isEmpty);
  });

  test('an imdb id is required and a failing map is an error', () async {
    final noId = await run('megaplay', _network(), const {
      'type': 'movie',
      'id': '603',
    });
    expect(noId.error, isNotNull);

    final down = await run('megaplay', (Seen r) => status(502), const {
      'type': 'movie',
      'id': 'tt1',
    });
    expect(down.error, isNotNull);
    expect(down.streams, isEmpty);
    expect(jsonEncode(down.streams), '[]');
  });
}
