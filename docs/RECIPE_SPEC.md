# Recipe format

A recipe is a JSON object:

```json
{
  "id": "videasy",
  "name": "Videasy",
  "description": "...",
  "rank": 110,
  "defaultEnabled": false,
  "credits": [{ "author": "...", "project": "...", "url": "...", "source": "...", "license": "..." }],
  "vars": { "api": "https://...", "servers": ["a", "b"] },
  "steps": [ ... ]
}
```

`id` is lower case (letters, digits, `-` and `_`) and names the file. `requires` (optional) is the runtime level the recipe needs; a runtime with a lower `recipeRuntimeLevel` refuses the recipe. Level 2 added the `entries` filter, `bodyEncoding` and the `base64url` response. Level 3 added `headersAs`. Level 4 added the stream fields `expiresAt`, `lang` and `size`; a recipe that emits them sets `"requires": 4`, and `validateRecipe` reports one that does not. Level 5 added the `sniff` step, which needs a web view in the app, and the stream field `carryQuery`; a recipe that uses either sets `"requires": 5`. Level 6 added the stream field `skipImagePrefix`; a recipe that uses it sets `"requires": 6`. `validateRecipe` reports a recipe that does not. `credits` is required: say where the steps come from. `liveSamples` (optional) replaces the sample movie and episode that `dart run bin/pack.dart live` runs, for a site that only has some titles. `vars` are visible to every step. The app adds its inputs (`type`, `id`, `tmdb`, `title`, `year`, ...) on top.

## Metadata

An app lists its sources from the recipes, so it needs no code per source. Five fields describe a recipe:

- `name`: what the list shows.
- `description` (optional): one plain sentence under the name.
- `rank` (optional, a whole number): the default order. Lower comes first. A recipe without one comes after every ranked one, ordered by id.
- `defaultEnabled` (optional, true or false): whether the source starts on. Default `true`. The user can switch it either way; a choice the user made is never overwritten by the pack.
- `audio` (optional, `"multi"` or `"english"`): `multi` means the source offers several audio languages for one title; `english` is the default. An app whose user prefers a language other than English should look for a link in that language among the `multi` sources first, and only then fall back to the usual order. Set `multi` only for a source that offers a choice of languages for one title. Leave it out for a source with one fixed dub or one original audio plus one dub: an absent `audio` reads as `english`, and the app's walk for another language does not ask it first.

`Pack.infos` returns these as `RecipeInfo` objects (with `audio` and `multilang`), already sorted by `rank`, then id.

Ranks share one scale with the one source an app builds in: 10 is Torrentio with Real-Debrid. Recipes start at 20 and go up in steps of 10, so a new recipe fits between two others without renumbering. The current ranks are vidlink 20, then vidzee 21 and the other Hindi sources desiflix 22, hdhub 23, allmovieland 24 and meowtv 25, then megaplay 35, vixsrc 50, cinejoy 60, vidup 70, moviebox 80, then the three that load a page in a web view, vidfast 85, 111movies 86 and vidsrc 87, then vidspark 90, then the ones that start off: notorrent 110, vidcore 120 and videasy 130. A source that needs a web view is slow (usually 5 to 25 seconds), so it goes after every plain HTTP source that starts on. A source that starts off goes after every one that starts on. A recipe that should come last uses 150 or more.

These fields are plain top-level keys, so they need no new runtime level. A runtime that does not know them ignores them: it reads only `id`, `requires`, `vars` and `steps`, and `validateRecipe` does not reject unknown keys. A wrong type is reported by `validateRecipe` and is read as absent by `RecipeInfo`.

## Values

Any string may contain `{{ expression }}`.

- A string that is only one expression keeps the type of the result (a number, a list, a map).
- A string with text around expressions is interpolated. A missing value becomes an empty string.
- An expression is a path (`server.name`, `servers.0`) or a quoted literal (`'x'`), followed by filters: `{{ id | split:':' | at:1 }}`. Quote an argument that contains `:` or `|`.
- `{ "$join": [...], "sep": " - ", "default": "..." }` joins the non-empty parts.
- `{ "$first": [...] }` is the first non-empty part.
- Maps and lists are evaluated entry by entry.

## Filters

| Filter | Result |
|---|---|
| `urlenc` | percent-encodes |
| `lower`, `trim`, `capitalize` | text |
| `split:sep` | list of strings |
| `at:n` | item `n` of a list, or nothing |
| `prefix:p` | the value if it starts with `p`, else empty |
| `digits` | the first run of digits, else empty |
| `default:x` | `x` when the value is empty |
| `map:a=b,c=d` | replaces listed values, passes the others |
| `height` | `720p` or `720` -> 720, `4K` -> 2160, anything else nothing |
| `entries` | a map as a list of `{key, value}`, to loop over keyed results |
| `json` | parses a JSON string, passes a structure through |
| `errorJson` | true for a short JSON object with an `error` key |

## Steps

Steps run in order. Any step may have `"when": { "value": ..., "equals": ..., "not": true }`: it runs only if the value is non-empty (or equals `equals`). `not` flips the test.

| `op` | Fields | Does |
|---|---|---|
| `set` | `as`, `value` | stores a value |
| `require` | `value`, optional `equals` and `not`, `msg` | stops the current scope when the test fails |
| `extract` | `from`, `regex` (one or a list, tried in order), `group` (default 1), `as` | stores the first match, or an empty string |
| `get`, `post` | `url`, `query`, `headers`, `body`, `bodyEncoding` (`base64url`), `response` (`text`, `json` or `base64url`), `as`, `headersAs` | sends a request and stores the reply |
| `sniff` | `url`, `match` (a list), `timeout` (seconds, default 40, at most 120), `playAfter` (seconds, optional), `as` | loads a page in the app's web view and stores the first matching request as a map with `url`, `kind`, `seconds` and `headers` (level 5) |
| `foreach` | `in`, `as`, `steps`, `parallel`, `retryOnTimeout` | runs the steps for each item; a failed item is skipped |
| `tryEach` | `in`, `as`, `steps` | like `foreach`, in order, and stops at the first item that emits a stream |
| `emit` | `stream` or `subtitle` | adds a result; skipped when `url` is empty |
| `log` | `message` | writes a line to the log |

`query` values that are empty are left out, and the rest are percent-encoded. A map `body` is sent as JSON. With `bodyEncoding: base64url` the body is decoded and sent as raw bytes, and `response: base64url` stores the raw reply as base64url without padding, for APIs that are not text. A reply that is not 2xx stops the scope. `headersAs` stores the reply headers as a map with lower-case names, for example `{{h.x-user}}`. Each request has a timeout set by the app.

A stream has `title`, `url`, `height` (a number or nothing), `format` (optional: `hls`, `mp4` or `dash`, so a player does not have to guess from a URL without an extension) and `headers`, the headers a player must send. Level 4 adds three optional fields:

- `expiresAt`: when the link stops working, in unix seconds (a number or numeric text). An app may run the recipe again shortly before this time to get a fresh link.
- `lang`: the audio language as a two-letter ISO 639-1 code (`en`), `original` when the source says the audio is the original one, or empty when unknown. Anything else is read as empty. An app uses it to put the audio a user wants first.
- `size`: the file size in bytes, when the source states it. Streams with the same `title` are one server at several qualities. A subtitle has `url`, `lang` and `headers`; a url already emitted is dropped.

Level 5 adds one more optional stream field, and level 6 one after it:

- `carryQuery` (`true` or `false`, default `false`): the player must append the query string of the stream `url` to every request it makes to the same host that has no query of its own. Set it for an HLS stream whose playlists use relative URIs (so a player drops the query when it resolves them) and whose host answers 401 to a child request that lacks the token, for example a master at `https://host/plp/<id>?token=...` with variants at `/plp/<id>/<hash>`. Leave it off otherwise. A request that already has a query keeps it. The app reads it as `RecipeStream.carryQuery`. It came in with the `sniff` step, so it is part of level 5.
- `skipImagePrefix` (`true` or `false`, default `false`, level 6): the media segments start with a decoy image (the server labels them as images, for example `image/jpeg`), followed by an MPEG-TS stream. The player must skip forward to the first run of aligned MPEG-TS sync bytes (`0x47` every 188 bytes) before it hands the data to its demuxer. Set it when a player fails on the segments with an error such as "Cannot find sync byte". A host that does not know the field plays the stream without skipping, and it fails, so a recipe that sets it also sets `"requires": 6`: a runtime below level 6 then leaves the recipe out instead of listing a source that cannot play. The app reads it as `RecipeStream.skipImagePrefix`.

### What a recipe must emit for quality

An app that honours a quality cap needs to tell two kinds of stream apart, so every stream should carry `format` and, when it is known, `height`.

- **Ladder**: one link per quality, such as a progressive MP4 file or an HLS media playlist for a single quality. Emit one stream per quality with its `height` and the same `title` per server. The app plays the highest one at or below the cap, or the lowest one when all are above it. Do not sort the streams yourself; the app orders them.
- **Adaptive**: one manifest that holds several renditions, such as an HLS master playlist or a DASH manifest. Emit it with `format` and no `height`. The app applies the cap inside the player and never rewrites the manifest, so audio and subtitle renditions keep working.

A stream with no `height` and no `format` is treated as a ladder stream of unknown quality and stays where it is.

## Web page capture

Some sites only reveal their stream URL after their own JavaScript runs. A `sniff` step lets the app find it:

```json
{ "op": "sniff", "url": "{{site}}/movie/{{tmdbId}}", "match": ["master\\.m3u8"], "timeout": 45, "playAfter": 8, "as": "hit" }
```

`url` and every `match` entry are templates. The step stores `hit` as a map: `hit.url`, `hit.kind` (`hls`, `mp4`, `dash`, or empty), `hit.seconds` (time from page start to the hit) and `hit.headers` (a map with lower-case names, such as `hit.headers.referer`). Like `headersAs`, it is read with `{{hit.headers.referer}}`.

What the host does:

- Loads `url` in a web view and watches every request, including those inside frames and those made with `fetch` and `XMLHttpRequest`.
- Returns the first request whose URL matches any `match` pattern, with the headers the web view sent.
- With `playAfter`, that many seconds after the page loads it calls `play()` on every `<video>` it can reach and sends one tap at the page centre.
- Gives up after `timeout` seconds. `kind` is the host's own classification of the response.

The step fails, like a failed request, when the app has no web view ("this app cannot open a web page"), when nothing matched in time ("no stream after N s"), or when `url` or `match` is empty.

To play the hit, pass its headers on in `emit`. A header whose value is empty is dropped, so a missing `origin` does not become an empty header:

```json
{
  "op": "emit",
  "stream": {
    "title": "Example",
    "url": "{{hit.url}}",
    "format": "{{hit.kind}}",
    "headers": {
      "Referer": "{{hit.headers.referer}}",
      "Origin": "{{hit.headers.origin}}",
      "User-Agent": "{{hit.headers.user-agent}}"
    }
  }
}
```

Notes for a recipe author:

- Match on the URL, not on a file extension. Some hosts serve a stream from a URL with no extension.
- The URL is usually signed and short lived. Never store it.
- A web view is slow, usually 5 to 25 seconds. Rank the recipe after the plain HTTP sources.
- `dart run bin/pack.dart live` has no web view, so it skips these recipes. `check` still validates them.
- The host cannot solve captchas or send a real touch, and a recipe must not try to work around that.

## Limits

`extract` reads at most the first 1,000,000 characters of its `from` text, and a pattern may be at most 500 characters. A longer pattern fails the step (`validateRecipe` reports it too).

## Failure

A failure stops the current scope. At the top that gives an empty result with the reason in `error`. Inside `foreach` or `tryEach` it skips that item, and what the item emitted is discarded.

Anything a recipe cannot express, for example a site that needs a local hash or AES step, needs a change in the app instead.
