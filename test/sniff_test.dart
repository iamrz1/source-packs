import 'package:source_packs/source_packs.dart';
import 'package:test/test.dart';

import 'support.dart';

// What level 5 added: the `sniff` step, which loads a page in the app's web
// view and keeps the first matching request.

Map<String, dynamic> _recipe(
  List<Map<String, dynamic>> steps, {
  int? requires = 5,
}) =>
    {
      'id': 'x',
      'name': 'X',
      if (requires != null) 'requires': requires,
      'credits': [
        {'author': 'a', 'url': 'https://u'},
      ],
      'steps': steps,
    };

Map<String, dynamic> _sniff([Map<String, dynamic> extra = const {}]) => {
      'op': 'sniff',
      'url': 'https://site/{{id}}',
      'match': [r'master\.m3u8'],
      'as': 'hit',
      ...extra,
    };

Map<String, dynamic> _emitHit() => {
      'op': 'emit',
      'stream': {
        'title': 'T',
        'url': '{{hit.url}}',
        'format': '{{hit.kind}}',
        'headers': {
          'Referer': '{{hit.headers.referer}}',
          'Origin': '{{hit.headers.origin}}',
          'User-Agent': '{{hit.headers.user-agent}}',
        },
      },
    };

const _hit = SniffHit(
  url: 'https://cdn/master.m3u8?s=1',
  kind: 'hls',
  headers: {'Referer': 'https://site/', 'user-agent': 'UA'},
  seconds: 4.5,
);

Future<RecipeResult> _run(
  List<Map<String, dynamic>> steps,
  RecipeSniffer? sniffer,
) =>
    RecipeInterpreter(
      FakeHttp((_) => status(404)),
      sniffer: sniffer,
    ).run(_recipe(steps), {'id': '42'});

void main() {
  test('the hit is stored as a map, and templates reach its headers', () async {
    final sniffer = FakeSniffer(_hit);
    final result = await _run([
      _sniff(),
      _emitHit(),
      {
        'op': 'emit',
        'stream': {'title': 'secs', 'url': 'https://x/{{hit.seconds}}'},
      },
    ], sniffer);

    expect(result.error, isNull);
    final s = result.streams.first;
    expect(s.url, 'https://cdn/master.m3u8?s=1');
    expect(s.format, 'hls');
    expect(s.headers, {'Referer': 'https://site/', 'User-Agent': 'UA'});
    expect(result.streams.last.url, 'https://x/4.5');
  });

  test(
    'header names are lower-cased, a missing header is not emitted',
    () async {
      final result = await _run([_sniff(), _emitHit()], FakeSniffer(_hit));

      expect(result.streams.single.headers.keys, ['Referer', 'User-Agent']);
    },
  );

  test(
    'the request carries the templated url, match, timeout and playAfter',
    () async {
      final sniffer = FakeSniffer(_hit);
      await _run([
        _sniff({
          'url': 'https://{{id}}.site/p',
          'match': [r'{{id}}\.m3u8', 'b'],
          'timeout': 45,
          'playAfter': 8,
        }),
      ], sniffer);

      final r = sniffer.seen.single;
      expect(r.url, 'https://42.site/p');
      expect(r.match, [r'42\.m3u8', 'b']);
      expect(r.timeoutSecs, 45);
      expect(r.playAfterSecs, 8);
    },
  );

  test('timeout defaults to 40 and playAfter to never', () async {
    final sniffer = FakeSniffer(_hit);
    await _run([_sniff()], sniffer);

    expect(sniffer.seen.single.timeoutSecs, 40);
    expect(sniffer.seen.single.playAfterSecs, isNull);
  });

  test('a huge timeout is cut to the cap', () async {
    final sniffer = FakeSniffer(_hit);
    await _run([
      _sniff({'timeout': 9999}),
    ], sniffer);

    expect(sniffer.seen.single.timeoutSecs, maxSniffSecs);
  });

  test('no hit stops the scope and says how long it waited', () async {
    final result = await _run([
      _sniff({'timeout': 30}),
      _emitHit(),
    ], FakeSniffer(null));

    expect(result.streams, isEmpty);
    expect(result.error, 'no stream after 30 s');
  });

  test('no web view stops the scope with a reason', () async {
    final result = await _run([_sniff(), _emitHit()], null);

    expect(result.streams, isEmpty);
    expect(result.error, 'this app cannot open a web page');
  });

  test(
    'an empty url or match stops the scope without opening a page',
    () async {
      for (final extra in [
        {'url': '{{nothing}}'},
        {'match': <String>[]},
        {
          'match': ['{{nothing}}'],
        },
      ]) {
        final sniffer = FakeSniffer(_hit);
        final result = await _run([_sniff(extra)], sniffer);

        expect(result.error, 'sniff needs a url and a match', reason: '$extra');
        expect(sniffer.seen, isEmpty);
      }
    },
  );

  test('a bad pattern stops the scope', () async {
    final sniffer = FakeSniffer(_hit);
    final result = await _run([
      _sniff({
        'match': ['('],
      }),
    ], sniffer);

    expect(result.error, contains('bad match pattern'));
    expect(sniffer.seen, isEmpty);
  });

  test('inside a loop a failed sniff skips the item only', () async {
    final result = await _run([
      {
        'op': 'foreach',
        'in': ['a', 'b'],
        'as': 'p',
        'steps': [_sniff(), _emitHit()],
      },
    ], FakeSniffer(null));

    expect(result.error, isNull);
    expect(result.streams, isEmpty);
  });

  group('validation', () {
    test('accepts a sniff step at level 5', () {
      expect(validateRecipe(_recipe([_sniff(), _emitHit()])), isEmpty);
    });

    test('reports a sniff step without requires 5, also inside a loop', () {
      final steps = [
        _sniff(),
        {
          'op': 'foreach',
          'in': ['a'],
          'as': 'p',
          'steps': [_sniff()],
        },
      ];
      for (final requires in [null, 4]) {
        final problems = validateRecipe(_recipe(steps, requires: requires));
        expect(
          problems.where((p) => p.contains('"sniff" needs "requires": 5')),
          hasLength(2),
          reason: 'requires: $requires',
        );
      }
    });

    test('reports missing fields and wrong types', () {
      final problems = validateRecipe(
        _recipe([
          {'op': 'sniff'},
          _sniff({'match': 'master'}),
          _sniff({'match': <String>[]}),
          _sniff({'timeout': 'x', 'playAfter': -1}),
          _sniff({
            'match': ['('],
          }),
        ]),
      ).join('\n');

      expect(problems, contains('steps[0] (sniff): "url" is missing'));
      expect(problems, contains('steps[0] (sniff): "match" is missing'));
      expect(problems, contains('steps[0] (sniff): "as" is missing'));
      expect(problems, contains('steps[1] (sniff): "match" must be a list'));
      expect(problems, contains('steps[2] (sniff): "match" must be a list'));
      expect(problems, contains('steps[3] (sniff): "playAfter" must be'));
      expect(problems, contains('steps[4] (sniff): bad match "("'));
    });

    test('a template in match is not compiled as a pattern', () {
      expect(
        validateRecipe(
          _recipe([
            _sniff({
              'match': ['{{x}}('],
            }),
          ]),
        ),
        isEmpty,
      );
    });

    test('recipeUsesSniff finds a nested step', () {
      expect(recipeUsesSniff(_recipe([_sniff()])), isTrue);
      expect(
        recipeUsesSniff(
          _recipe([
            {
              'op': 'tryEach',
              'in': ['a'],
              'as': 'p',
              'steps': [_sniff()],
            },
          ]),
        ),
        isTrue,
      );
      expect(
        recipeUsesSniff(
          _recipe([
            {'op': 'set', 'as': 'a', 'value': '1'},
          ]),
        ),
        isFalse,
      );
    });
  });

  group('skipImagePrefix', () {
    Future<RecipeStream> stream(dynamic value) async {
      final result = await RecipeInterpreter(FakeHttp((_) => status(404))).run(
        _recipe([
          {
            'op': 'emit',
            'stream': {
              'title': 't',
              'url': 'https://h/v',
              if (value != null) 'skipImagePrefix': value,
            },
          },
        ], requires: 6),
        {},
      );
      return result.streams.single;
    }

    test('is off unless the recipe sets it', () async {
      expect((await stream(null)).skipImagePrefix, isFalse);
      expect((await stream(false)).skipImagePrefix, isFalse);
      expect((await stream('nope')).skipImagePrefix, isFalse);
      expect((await stream('{{missing}}')).skipImagePrefix, isFalse);
    });

    test('true, or text that says true, turns it on', () async {
      expect((await stream(true)).skipImagePrefix, isTrue);
      expect((await stream('true')).skipImagePrefix, isTrue);
    });

    test('is independent of carryQuery', () async {
      final result = await RecipeInterpreter(FakeHttp((_) => status(404))).run(
        _recipe([
          {
            'op': 'emit',
            'stream': {
              'title': 't',
              'url': 'https://h/v',
              'carryQuery': true,
              'skipImagePrefix': false,
            },
          },
        ], requires: 6),
        {},
      );
      final s = result.streams.single;
      expect([s.carryQuery, s.skipImagePrefix], [true, false]);
    });

    test('validation checks the type and needs requires 6', () {
      Map<String, dynamic> emit(dynamic v) => {
            'op': 'emit',
            'stream': {'title': 't', 'url': 'u', 'skipImagePrefix': v},
          };

      expect(validateRecipe(_recipe([emit(true)], requires: 6)), isEmpty);
      expect(
        validateRecipe(_recipe([emit(1)], requires: 6)).join(),
        contains('"skipImagePrefix" must be true or false'),
      );
      for (final level in [null, 5]) {
        expect(
          validateRecipe(_recipe([emit(true)], requires: level)).join(),
          contains('"skipImagePrefix" needs "requires": 6'),
          reason: 'requires: $level',
        );
      }
    });
  });

  group('carryQuery', () {
    Future<RecipeStream> stream(dynamic value) async {
      final result = await RecipeInterpreter(FakeHttp((_) => status(404))).run(
        _recipe([
          {
            'op': 'emit',
            'stream': {
              'title': 't',
              'url': 'https://h/v',
              if (value != null) 'carryQuery': value,
            },
          },
        ]),
        {},
      );
      return result.streams.single;
    }

    test('is off unless the recipe sets it', () async {
      expect((await stream(null)).carryQuery, isFalse);
      expect((await stream(false)).carryQuery, isFalse);
      expect((await stream('nope')).carryQuery, isFalse);
      expect((await stream('{{missing}}')).carryQuery, isFalse);
    });

    test('true, or text that says true, turns it on', () async {
      expect((await stream(true)).carryQuery, isTrue);
      expect((await stream('true')).carryQuery, isTrue);
    });

    test('validation checks the type and needs requires 5', () {
      Map<String, dynamic> emit(dynamic v) => {
            'op': 'emit',
            'stream': {'title': 't', 'url': 'u', 'carryQuery': v},
          };

      expect(validateRecipe(_recipe([emit(true)])), isEmpty);
      expect(
        validateRecipe(_recipe([emit(1)])).join(),
        contains('"carryQuery" must be true or false'),
      );
      expect(
        validateRecipe(_recipe([emit(true)], requires: 4)).join(),
        contains('"carryQuery" needs "requires": 5'),
      );
    });
  });

  test('a runtime below the level a recipe needs refuses it', () async {
    // The level is a constant, so check the rule through `requires`: a recipe
    // that needs one level more than this runtime offers is refused unrun.
    final sniffer = FakeSniffer(_hit);
    final result = await RecipeInterpreter(
      FakeHttp((_) => status(404)),
      sniffer: sniffer,
    ).run(_recipe([_sniff()], requires: recipeRuntimeLevel + 1), {});

    expect(result.error, contains('needs runtime level'));
    expect(sniffer.seen, isEmpty);
    expect(recipeRuntimeLevel, 6);
  });
}
