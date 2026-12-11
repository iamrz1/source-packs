/// What the host should capture from a page.
class SniffRequest {
  /// The page to load.
  final String url;

  /// Regular expressions. A request URL that matches any one is a hit.
  final List<String> match;

  /// Longest the host may wait for a hit, in seconds.
  final int timeoutSecs;

  /// When set, this many seconds after the page loads the host calls `play()`
  /// on every `<video>` it can reach and sends one tap at the page centre.
  /// Null means never.
  final int? playAfterSecs;

  const SniffRequest({
    required this.url,
    required this.match,
    this.timeoutSecs = 40,
    this.playAfterSecs,
  });
}

/// The first matching request.
class SniffHit {
  /// The URL the page requested.
  final String url;

  /// `hls`, `mp4`, `dash`, or empty when the host cannot tell.
  final String kind;

  /// The headers the web view sent, with lower-case names (`referer`,
  /// `origin`, `user-agent`, ...).
  final Map<String, String> headers;

  /// Time from the start of the page load to the hit, in seconds.
  final double seconds;

  const SniffHit({
    required this.url,
    required this.kind,
    required this.headers,
    required this.seconds,
  });
}

/// What a recipe needs from a web view. An app passes an adapter over its own
/// web view. The package has none, so the `sniff` step fails without one.
abstract class RecipeSniffer {
  /// Loads [request] and returns the first matching request, or null when
  /// nothing matched in time.
  Future<SniffHit?> sniff(SniffRequest request);
}
