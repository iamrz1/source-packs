import 'package:source_packs/source_packs.dart';
import 'package:test/test.dart';

import 'support.dart';

// vidsrc: the player sits in a cross-origin iframe and starts after a tap. The
// first request worth keeping is an HLS master at /plp/<id>?token=..., with no
// file extension. Its playlists use relative URIs and the host answers 401 to a
// child request without the token, so the stream carries `carryQuery`. The
// segments are a JPEG followed by MPEG-TS, so it also sets `skipImagePrefix`.

const _hit = SniffHit(
  url: 'https://vintagefilmphotography.space/plp/abc_DEF-1?token=JWT.PART.SIG',
  kind: 'hls',
  headers: {
    'referer': 'https://stellarconductornexus.com/',
    'origin': 'https://stellarconductornexus.com',
    'user-agent': 'WebViewUA',
  },
  seconds: 8.0,
);

const _movie = {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'};

void main() {
  test('a movie loads the embed page and waits for the /plp/ master', () async {
    final sniffer = FakeSniffer(_hit);
    await runSniff('vidsrc', sniffer, _movie);

    final r = sniffer.seen.single;
    expect(r.url, 'https://vidsrc.sh/embed/movie?tmdb=603&autoplay=1');
    expect(r.match, [r'/plp/[A-Za-z0-9_-]+\?token=']);
    expect(r.timeoutSecs, 45);
    expect(r.playAfterSecs, 4);
  });

  test('the pattern matches the master and not its children', () async {
    final sniffer = FakeSniffer(_hit);
    await runSniff('vidsrc', sniffer, _movie);
    final match = RegExp(sniffer.seen.single.match.single);

    expect(match.hasMatch(_hit.url), isTrue);
    expect(
        match.hasMatch('https://h.space/plp/abc_DEF-1/hash?token=T'), isFalse);
    expect(match.hasMatch('https://h.space/staticp/a/b/seg.jpg'), isFalse);
  });

  test('an episode loads the tv embed page with season and episode', () async {
    final sniffer = FakeSniffer(_hit);
    await runSniff('vidsrc', sniffer, {
      'type': 'series',
      'id': 'tt0944947:2:5',
      'tmdb': 'tmdb:1399',
    });

    expect(
      sniffer.seen.single.url,
      'https://vidsrc.sh/embed/tv?tmdb=1399&season=2&episode=5&autoplay=1',
    );
  });

  test('the stream is adaptive HLS that carries its query, with the headers',
      () async {
    final result = await runSniff('vidsrc', FakeSniffer(_hit), _movie);

    expect(result.error, isNull);
    final s = result.streams.single;
    expect(s.title, 'VidSrc');
    expect(s.url, _hit.url);
    expect(s.format, 'hls');
    expect(s.height, isNull);
    expect(s.carryQuery, isTrue);
    expect(s.skipImagePrefix, isTrue);
    expect(s.headers, {
      'Referer': 'https://stellarconductornexus.com/',
      'Origin': 'https://stellarconductornexus.com',
      'User-Agent': 'WebViewUA',
    });
  });

  test('no hit gives nothing and says why', () async {
    final result = await runSniff('vidsrc', FakeSniffer(null), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, 'no stream after 45 s');
  });

  test('needs level 6, so a level 5 host leaves it out', () {
    final recipe = loadRecipe('vidsrc');

    expect(validateRecipe(recipe), isEmpty);
    expect(
      validateRecipe({...recipe, 'requires': 5}).join(),
      contains('"skipImagePrefix" needs "requires": 6'),
    );
  });

  test('is enabled by default and ranks just after 111movies', () {
    final info = RecipeInfo.fromRecipe('vidsrc', loadRecipe('vidsrc'));

    expect(info.defaultEnabled, isTrue);
    expect(info.rank, 87);
    expect(loadRecipe('vidsrc')['requires'], 6);
  });
}
