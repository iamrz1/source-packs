import 'package:source_packs/source_packs.dart';
import 'package:test/test.dart';

import 'support.dart';

// vidlink: enc-dec.app encrypts the TMDB id. vidlink.pro varies its answer on
// the X-Playback-Environment request header. With the default it returns
// progressive MP4 files by quality, which for some titles are a placeholder page
// of another site. The recipe asks for the default first and, when that has no
// usable file, asks again with `dash-hevc`, which returns a DASH manifest that
// needs a Cookie header. Both come with subtitles. The MP4 file host rejects any
// Referer and any browser User-Agent, so those streams carry no headers at all.

Map<String, dynamic> _dashPayload() => {
      'sourceId': 'mwVault',
      'stream': {
        'id': 'primary',
        'type': 'dash',
        'deliveryType': 'dash',
        'TTL': 3600,
        'expiresAt': 1796822407,
        'requiresProxy': true,
        'playlist': 'https://cdn7.example/dash/123_h265/index_web.mpd',
        'playlistHeaders': {
          'Cookie': 'Edge-Cache-Cookie=urlprefix=abc:sign=def'
        },
        'playbackMetadata': {'format': 'DASH', 'codecName': 'hevc'},
        'captions': [
          {'url': 'https://sub/en.srt', 'language': 'English', 'type': 'srt'},
        ],
      },
    };

/// What the API answers with the default environment for a title it only
/// knows from a third-party page: every quality is the same placeholder.
Map<String, dynamic> _placeholderPayload() => {
      'sourceId': 'mwVault',
      'stream': {
        'id': 'primary',
        'type': 'file',
        'qualities': {
          for (final q in ['360', '480', '720'])
            q: {
              'type': 'mp4',
              'url': 'https://www.fzmovies.net/movie-Fight Club--hmp4.htm-h265',
              'codecName': 'hevc',
            },
        },
        'captions': [
          {'url': 'https://sub/en.srt', 'language': 'English', 'type': 'srt'},
        ],
      },
    };

Map<String, dynamic> _payload() => {
      'sourceId': 'mwVault',
      'stream': {
        'id': 'primary',
        'type': 'file',
        'qualities': {
          '360': {
            'type': 'mp4',
            'url': 'https://cdn/360.mp4',
            'codecName': 'hevc'
          },
          '720': {
            'type': 'mp4',
            'url': 'https://cdn/720.mp4',
            'codecName': 'hevc'
          },
          '1080': {
            'type': 'mp4',
            'url': 'https://cdn/1080.mp4',
            'codecName': 'hevc'
          },
        },
        'captions': [
          {'url': 'https://sub/en.srt', 'language': 'English', 'type': 'srt'},
          {'url': 'https://sub/fr.srt', 'language': 'French', 'type': 'srt'},
        ],
        'TTL': 3600,
      },
    };

Handler _network({Object? payload, bool encFails = false}) => (Seen r) {
      if (r.url.path == '/api/enc-vidlink') {
        return encFails
            ? okJson({'status': 400, 'error': 'bad'})
            : okJson({
                'status': 200,
                'result': 'ENC${r.url.queryParameters['text']}'
              });
      }
      if (r.url.host == 'vidlink.pro') {
        return RecipeResponse(
            200, payload == null ? 'null' : _jsonText(payload));
      }
      return status(404);
    };

String _jsonText(Object o) => okJson(o).body;

/// vidlink.pro as it answers by environment: [dash] for `dash-hevc`, [other]
/// for anything else.
Handler _byEnvironment({Object? dash, Object? other}) {
  final base = _network();
  return (Seen r) {
    if (r.url.host != 'vidlink.pro') return base(r);
    final payload =
        r.headers['X-Playback-Environment'] == 'dash-hevc' ? dash : other;
    return RecipeResponse(200, payload == null ? 'null' : _jsonText(payload));
  };
}

const _movie = {'type': 'movie', 'id': 'tt0133093', 'tmdb': '603'};

void main() {
  test('a movie gives every quality as an MP4 with its height', () async {
    final result = await run('vidlink', _network(payload: _payload()), _movie);

    expect(result.error, isNull);
    expect(result.streams.map((s) => s.height), [360, 720, 1080]);
    expect(result.streams.map((s) => s.url), [
      'https://cdn/360.mp4',
      'https://cdn/720.mp4',
      'https://cdn/1080.mp4',
    ]);
    expect(result.streams.first.title, 'VidLink - Original audio');
    expect(result.streams.map((s) => s.format).toSet(), {'mp4'});
  });

  test('the streams carry no headers: the file host rejects a Referer',
      () async {
    final result = await run('vidlink', _network(payload: _payload()), _movie);

    for (final s in result.streams) {
      expect(s.headers, isEmpty);
    }
  });

  test('subtitles keep their url and a lower-case language', () async {
    final result = await run('vidlink', _network(payload: _payload()), _movie);

    expect(result.subtitles.map((s) => '${s.lang} ${s.url}'), [
      'english https://sub/en.srt',
      'french https://sub/fr.srt',
    ]);
  });

  test('the encrypted id goes into the movie path', () async {
    final http = FakeHttp(_network(payload: _payload()));
    await RecipeInterpreter(http).run(loadRecipe('vidlink'), _movie);

    expect(http.seen.first.url.queryParameters['text'], '603');
    expect(http.seen.last.url.toString(),
        'https://vidlink.pro/api/b/movie/ENC603');
  });

  test('a series adds the season and episode to the path', () async {
    final http = FakeHttp(_network(payload: _payload()));
    await RecipeInterpreter(http).run(loadRecipe('vidlink'), {
      'type': 'series',
      'id': 'tt0944947:2:5',
      'tmdb': 'tmdb:1399',
    });

    expect(http.seen.first.url.queryParameters['text'], '1399');
    expect(http.seen.last.url.path, '/api/b/tv/ENC1399/2/5');
  });

  test('vidlink answering null gives nothing and says so', () async {
    final result = await run('vidlink', _network(), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, 'vidlink returned no usable stream');
  });

  test('enc-dec.app refusing the id gives nothing', () async {
    final result = await run('vidlink', _network(encFails: true), _movie);

    expect(result.error, 'enc-vidlink gave no id');
  });

  test('a stream without a url is skipped', () async {
    final payload = _payload();
    ((payload['stream'] as Map)['qualities'] as Map)['720'] = {'type': 'mp4'};
    final result = await run('vidlink', _network(payload: payload), _movie);

    expect(result.streams.map((s) => s.height), [360, 1080]);
  });

  test('a series without season and episode, or without tmdb, is skipped',
      () async {
    for (final inputs in [
      {'type': 'series', 'id': 'tt0944947', 'tmdb': '1399'},
      {'type': 'movie', 'id': 'tt0133093'},
    ]) {
      final http = FakeHttp(_network(payload: _payload()));
      final result =
          await RecipeInterpreter(http).run(loadRecipe('vidlink'), inputs);

      expect(result.streams, isEmpty, reason: '$inputs');
      expect(http.seen, isEmpty, reason: '$inputs');
    }
  });

  test('a network error gives nothing and does not throw', () async {
    final result = await RecipeInterpreter(
      FakeHttp((_) => throw StateError('offline')),
    ).run(loadRecipe('vidlink'), _movie);

    expect(result.streams, isEmpty);
    expect(result.error, isNotNull);
  });

  group('the dash-hevc environment', () {
    test('real files in the default answer end the walk: no second request',
        () async {
      final http = FakeHttp(
        _byEnvironment(other: _payload(), dash: _dashPayload()),
      );
      final result =
          await RecipeInterpreter(http).run(loadRecipe('vidlink'), _movie);

      final api = http.seen.where((r) => r.url.host == 'vidlink.pro').toList();
      expect(api, hasLength(1));
      expect(api.single.headers.containsKey('X-Playback-Environment'), isFalse);
      expect(result.streams.map((s) => s.format).toSet(), {'mp4'});
      expect(result.streams.map((s) => s.height), [360, 720, 1080]);
    });

    test('a placeholder answer is followed by a dash-hevc request', () async {
      final http = FakeHttp(
        _byEnvironment(other: _placeholderPayload(), dash: _dashPayload()),
      );
      final result =
          await RecipeInterpreter(http).run(loadRecipe('vidlink'), _movie);

      final api = http.seen.where((r) => r.url.host == 'vidlink.pro').toList();
      expect(api, hasLength(2));
      expect(api.first.headers.containsKey('X-Playback-Environment'), isFalse);
      expect(api.last.headers['X-Playback-Environment'], 'dash-hevc');
      expect(api.last.url.path, api.first.url.path);
      expect(result.streams.map((s) => s.format), ['dash']);
    });

    test('subtitles come once, from the answer that was used', () async {
      final placeholder = _placeholderPayload();
      ((placeholder['stream'] as Map)['captions'] as List)
          .add({'url': 'https://sub/other.srt', 'language': 'Other'});
      final result = await run(
        'vidlink',
        _byEnvironment(other: placeholder, dash: _dashPayload()),
        _movie,
      );

      expect(result.subtitles.map((c) => c.url), ['https://sub/en.srt']);
    });

    test('two unusable answers give an error and nothing else', () async {
      final result = await run(
        'vidlink',
        _byEnvironment(
          other: _placeholderPayload(),
          dash: _placeholderPayload(),
        ),
        _movie,
      );

      expect(result.streams, isEmpty);
      expect(result.subtitles, isEmpty);
      expect(result.error, 'vidlink returned no usable stream');
    });

    test('a failing second request is reported', () async {
      final base = _byEnvironment(other: _placeholderPayload());
      final result = await run(
        'vidlink',
        (r) => r.headers['X-Playback-Environment'] == 'dash-hevc'
            ? status(500)
            : base(r),
        _movie,
      );

      expect(result.streams, isEmpty);
      expect(result.error, contains('HTTP 500'));
    });

    test('a manifest is one adaptive DASH stream with its cookie and expiry',
        () async {
      final result = await run(
        'vidlink',
        _byEnvironment(dash: _dashPayload()),
        _movie,
      );

      expect(result.error, isNull);
      final s = result.streams.single;
      expect(s.title, 'VidLink - Original audio');
      expect(s.url, 'https://cdn7.example/dash/123_h265/index_web.mpd');
      expect(s.format, 'dash');
      expect(s.height, isNull);
      expect(s.expiresAt, 1796822407);
      expect(s.headers, {'Cookie': 'Edge-Cache-Cookie=urlprefix=abc:sign=def'});
      expect(result.subtitles.map((c) => c.url), ['https://sub/en.srt']);
    });

    test('a series gets the same stream from the tv path', () async {
      final http = FakeHttp(_byEnvironment(dash: _dashPayload()));
      final result = await RecipeInterpreter(http).run(loadRecipe('vidlink'), {
        'type': 'series',
        'id': 'tt0944947:1:1',
        'tmdb': '1399',
      });

      expect(http.seen.last.url.path, '/api/b/tv/ENC1399/1/1');
      expect(result.streams.single.format, 'dash');
    });

    test('a manifest without a cookie is emitted without a Cookie header',
        () async {
      final payload = _dashPayload();
      (payload['stream'] as Map).remove('playlistHeaders');
      final result = await run(
        'vidlink',
        _byEnvironment(dash: payload),
        _movie,
      );

      expect(result.streams.single.headers, isEmpty);
    });

    test('real files in the dash-hevc answer are used when it has no manifest',
        () async {
      final result = await run(
        'vidlink',
        _byEnvironment(other: _placeholderPayload(), dash: _payload()),
        _movie,
      );

      expect(result.streams.map((s) => s.height), [360, 720, 1080]);
      expect(result.streams.map((s) => s.format).toSet(), {'mp4'});
    });

    test('a manifest wins over files and the files are not emitted', () async {
      final payload = _dashPayload();
      (payload['stream'] as Map)['qualities'] = {
        '720': {'type': 'mp4', 'url': 'https://cdn/720.mp4'},
      };
      final result = await run(
        'vidlink',
        _byEnvironment(dash: payload),
        _movie,
      );

      expect(result.streams.map((s) => s.format), ['dash']);
    });

    test('the fzmovies placeholder is not emitted', () async {
      final result = await run(
        'vidlink',
        _byEnvironment(dash: _placeholderPayload()),
        _movie,
      );

      expect(result.streams, isEmpty);
    });

    test('a placeholder is dropped and a real file next to it stays', () async {
      final payload = _placeholderPayload();
      ((payload['stream'] as Map)['qualities'] as Map)['1080'] = {
        'type': 'mp4',
        'url': 'https://cdn/1080.mp4',
      };
      final result = await run(
        'vidlink',
        _byEnvironment(dash: payload),
        _movie,
      );

      expect(result.streams.map((s) => s.url), ['https://cdn/1080.mp4']);
      expect(result.streams.single.height, 1080);
    });

    test('a url with spaces is not emitted, whatever the host', () async {
      final payload = _placeholderPayload();
      ((payload['stream'] as Map)['qualities'] as Map)['360'] = {
        'type': 'mp4',
        'url': 'https://other.cms/movie Fight Club.htm',
      };
      ((payload['stream'] as Map)['qualities'] as Map)
        ..remove('480')
        ..remove('720');
      final result = await run(
        'vidlink',
        _byEnvironment(dash: payload),
        _movie,
      );

      expect(result.streams, isEmpty);
    });
  });
}
