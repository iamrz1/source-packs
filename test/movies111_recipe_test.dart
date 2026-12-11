import 'package:source_packs/source_packs.dart';
import 'package:test/test.dart';

import 'support.dart';

// 111movies: the page redirects to a player that requests stream URLs with no
// file extension. A movie gave an HLS master that needs the player's Referer
// and Origin; an episode gave an MP4 that replays with no headers.

const _hls = SniffHit(
  url: 'https://v1.sublimnseshi.com/api?d=BLOB&token=T',
  kind: 'hls',
  headers: {
    'referer':
        'https://player.vidmario.net/embed/movie/603?showNextEpisode=true',
    'origin': 'https://player.vidmario.net',
    'user-agent': 'WebViewUA',
  },
  seconds: 5.1,
);

const _mp4 = SniffHit(
  url: 'https://v3.sublimnseshi.com/api?d=BLOB2&token=T2',
  kind: 'mp4',
  headers: {},
  seconds: 6.0,
);

const _movie = {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'};

void main() {
  test(
    'a movie loads the movie page and matches the extension-less URL',
    () async {
      final sniffer = FakeSniffer(_hls);
      await runSniff('111movies', sniffer, _movie);

      final r = sniffer.seen.single;
      expect(r.url, 'https://111movies.net/movie/603');
      expect(r.match, [r'sublimnseshi\.com/api\?d=']);
      expect(r.timeoutSecs, 40);
      expect(r.playAfterSecs, isNull);
      expect(
        RegExp(r.match.single).hasMatch(_hls.url) &&
            RegExp(r.match.single).hasMatch(_mp4.url),
        isTrue,
      );
    },
  );

  test('an episode loads the tv page with season and episode', () async {
    final sniffer = FakeSniffer(_mp4);
    await runSniff('111movies', sniffer, {
      'type': 'series',
      'id': 'tt0944947:1:3',
      'tmdb': '1399',
    });

    expect(sniffer.seen.single.url, 'https://111movies.net/tv/1399/1/3');
  });

  test('an HLS hit is emitted as HLS with the player headers', () async {
    final result = await runSniff('111movies', FakeSniffer(_hls), _movie);

    expect(result.error, isNull);
    final s = result.streams.single;
    expect(s.title, '111Movies');
    expect(s.url, _hls.url);
    expect(s.format, 'hls');
    expect(s.height, isNull);
    expect(s.headers, {
      'Referer':
          'https://player.vidmario.net/embed/movie/603?showNextEpisode=true',
      'Origin': 'https://player.vidmario.net',
      'User-Agent': 'WebViewUA',
    });
  });

  test('an MP4 hit with no headers emits no empty header', () async {
    final result = await runSniff('111movies', FakeSniffer(_mp4), _movie);

    final s = result.streams.single;
    expect(s.format, 'mp4');
    expect(s.headers, isEmpty);
  });

  test('a hit with no origin leaves Origin out', () async {
    final result = await runSniff(
      '111movies',
      FakeSniffer(
        const SniffHit(
          url: 'https://v1.sublimnseshi.com/api?d=X&token=Y',
          kind: 'hls',
          headers: {'referer': 'https://player.vidmario.net/'},
          seconds: 1,
        ),
      ),
      _movie,
    );

    expect(result.streams.single.headers, {
      'Referer': 'https://player.vidmario.net/',
    });
  });

  test('a kind the host cannot tell is emitted without a format', () async {
    final result = await runSniff(
      '111movies',
      FakeSniffer(
        const SniffHit(
          url: 'https://v1.sublimnseshi.com/api?d=X&token=Y',
          kind: '',
          headers: {},
          seconds: 1,
        ),
      ),
      _movie,
    );

    expect(result.streams.single.format, isNull);
  });

  test('no hit gives nothing and says why', () async {
    final result = await runSniff('111movies', FakeSniffer(null), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, 'no stream after 40 s');
  });

  test('is enabled by default and ranks just after vidfast', () {
    final info = RecipeInfo.fromRecipe('111movies', loadRecipe('111movies'));

    expect(info.defaultEnabled, isTrue);
    expect(info.rank, 86);
    expect(loadRecipe('111movies')['requires'], 5);
  });
}
