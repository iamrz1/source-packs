import 'package:source_packs/source_packs.dart';
import 'package:test/test.dart';

import 'support.dart';

// vidfast: the page needs a play() call, then it requests an HLS master
// playlist that replays with the page's Referer and Origin and the web view's
// user agent.

const _hit = SniffHit(
  url: 'https://moon.goldenkite.top/vd/TOKEN/master.m3u8?s=SIG',
  kind: 'hls',
  headers: {
    'referer': 'https://vidfast.vc/',
    'origin': 'https://vidfast.vc',
    'user-agent': 'WebViewUA',
    'accept': '*/*',
  },
  seconds: 19.2,
);

const _movie = {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'};

void main() {
  test('a movie loads the movie page and asks for a master playlist', () async {
    final sniffer = FakeSniffer(_hit);
    await runSniff('vidfast', sniffer, _movie);

    final r = sniffer.seen.single;
    expect(r.url, 'https://vidfast.vc/movie/603');
    expect(r.match, [r'master\.m3u8']);
    expect(r.timeoutSecs, 45);
    expect(r.playAfterSecs, 8);
  });

  test('an episode loads the tv page with season and episode', () async {
    final sniffer = FakeSniffer(_hit);
    await runSniff('vidfast', sniffer, {
      'type': 'series',
      'id': 'tt0944947:2:5',
      'tmdb': 'tmdb:1399',
    });

    expect(sniffer.seen.single.url, 'https://vidfast.vc/tv/1399/2/5');
  });

  test(
    'the stream is an adaptive HLS link with the headers of the hit',
    () async {
      final result = await runSniff('vidfast', FakeSniffer(_hit), _movie);

      expect(result.error, isNull);
      final s = result.streams.single;
      expect(s.title, 'Vidfast');
      expect(s.url, _hit.url);
      expect(s.format, 'hls');
      expect(s.height, isNull);
      expect(s.headers, {
        'Referer': 'https://vidfast.vc/',
        'Origin': 'https://vidfast.vc',
        'User-Agent': 'WebViewUA',
      });
    },
  );

  test('no hit gives nothing and says why', () async {
    final result = await runSniff('vidfast', FakeSniffer(null), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, 'no stream after 45 s');
  });

  test('an app without a web view gives nothing and says why', () async {
    final result = await RecipeInterpreter(
      FakeHttp((_) => status(404)),
    ).run(loadRecipe('vidfast'), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, 'this app cannot open a web page');
  });

  test(
    'a series without season and episode, or no id, opens no page',
    () async {
      final sniffer = FakeSniffer(_hit);
      final noEpisode = await runSniff('vidfast', sniffer, {
        'type': 'series',
        'id': 'tt0944947',
        'tmdb': '1399',
      });
      final noId = await runSniff('vidfast', sniffer, {
        'type': 'movie',
        'id': 'nm0000',
      });

      expect(noEpisode.error, contains('season'));
      expect(noId.error, 'no tmdb id');
      expect(sniffer.seen, isEmpty);
    },
  );

  test('is enabled by default and ranks after the plain HTTP sources', () {
    final info = RecipeInfo.fromRecipe('vidfast', loadRecipe('vidfast'));

    expect(info.defaultEnabled, isTrue);
    expect(info.rank, 85);
    expect(loadRecipe('vidfast')['requires'], 5);
  });
}
