import 'package:test/test.dart';

import 'support.dart';

// meowtv: per server, a single-use ticket is fetched, the stream reply is
// sealed, and enc-dec.app opens it into a link and the headers it needs.

const _hls = 'https://img1.example/hls/index.m3u8?Expires=1796001153&K=1';
const _acme = 'https://i-arch.example/stream/index.m3u8';

Handler _network({
  Map<String, String> links = const {'hindi': _hls, 'acme': _acme},
  Set<String> missing = const {},
  List<Seen>? seen,
}) {
  var tickets = 0;
  return (Seen r) {
    seen?.add(r);
    if (r.url.path == '/streams/ticket') {
      return okJson({'ticket': 't${++tickets}'});
    }
    if (r.url.host == 'api.meowtv.ru') {
      final server = r.url.queryParameters['s']!;
      if (missing.contains(server)) return status(404);
      return okJson({'n': server, 'd': 'sealed-$server'});
    }
    if (r.url.path == '/api/dec-meowtv') {
      final server = (r.json['data'] as Map)['n'] as String;
      return okJson({
        'status': 200,
        'result': {
          'language': 'Hindi',
          'url': links[server],
          'headers':
              server == 'acme' ? {'Referer': 'https://ref.example/'} : {},
        },
      });
    }
    return status(404);
  };
}

void main() {
  test('a movie gives both servers with the headers and the expiry', () async {
    final seen = <Seen>[];
    final result = await run(
      'meowtv',
      _network(seen: seen),
      const {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'},
    );

    expect(result.error, isNull);
    expect(result.streams.map((s) => '${s.title}:${s.url}').toList(), [
      'MeowTV Hindi:$_hls',
      'MeowTV Acme:$_acme',
    ]);
    final hindi = result.streams.first;
    expect(hindi.format, 'hls');
    expect(hindi.lang, 'hi');
    expect(hindi.height, isNull);
    expect(hindi.expiresAt, 1796001153);
    expect(hindi.headers, isEmpty);
    expect(result.streams.last.expiresAt, isNull);
    expect(result.streams.last.headers, {'Referer': 'https://ref.example/'});

    final streamCalls =
        seen.where((r) => r.url.path.startsWith('/streams/movie')).toList();
    expect(streamCalls.map((r) => r.url.path),
        ['/streams/movie/603', '/streams/movie/603']);
    expect(
        streamCalls.map((r) => r.url.queryParameters['s']), ['hindi', 'acme']);
    // One fresh ticket per server, sent with the stream request.
    expect(streamCalls.map((r) => r.headers['X-Stream-Ticket']), ['t1', 't2']);
    expect(streamCalls.first.headers['Origin'], 'https://meowtv.ru');
  });

  test('an episode uses the tv path', () async {
    final seen = <Seen>[];
    await run(
      'meowtv',
      _network(seen: seen),
      const {'type': 'series', 'id': 'tt0944947:2:5', 'tmdb': '1399'},
    );

    expect(
      seen
          .where((r) => r.url.path.startsWith('/streams/tv'))
          .map((r) => r.url.path)
          .toSet(),
      {'/streams/tv/1399/2/5'},
    );
  });

  test('a server with no stream or a blocked host is skipped', () async {
    final noAcme = await run(
      'meowtv',
      _network(missing: {'acme'}),
      const {'type': 'movie', 'id': 'tt1', 'tmdb': '1'},
    );
    expect(noAcme.streams.map((s) => s.title), ['MeowTV Hindi']);

    final blocked = await run(
      'meowtv',
      _network(links: {
        'hindi': 'https://lizer123.site/getm3u8?x=1',
        'acme': _acme,
      }),
      const {'type': 'movie', 'id': 'tt1', 'tmdb': '1'},
    );
    expect(blocked.streams.map((s) => s.title), ['MeowTV Acme']);
  });

  test('a tmdb id is required and a season needs an episode', () async {
    final noTmdb = await run('meowtv', _network(), const {
      'type': 'movie',
      'id': 'tt1',
    });
    expect(noTmdb.error, isNotNull);

    final noEpisode = await run('meowtv', _network(), const {
      'type': 'series',
      'id': 'tt1:1',
      'tmdb': '1',
    });
    expect(noEpisode.error, isNotNull);
    expect(noEpisode.streams, isEmpty);
  });
}
