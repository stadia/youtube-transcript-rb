# Changelog

All notable changes to this gem are documented here. Versions follow
[Semantic Versioning](https://semver.org/); before 1.0, a minor version bump may
contain breaking changes.

## [0.4.0] - 2026-12-18

### Breaking changes

- **Video IDs are validated before any request.** `fetch`, `list` and
  `fetch_all` accept only 11-character ASCII IDs made of letters, digits, `_`
  and `-`. Anything else (URLs, `nil`, other lengths, symbols) raises
  `InvalidVideoId` without contacting YouTube. Previously such values were sent
  to YouTube and failed later with a response-dependent error. With
  `fetch_all(continue_on_error: true)`, invalid IDs are reported to the block
  and the remaining videos are still processed. (#24)
- **Malformed caption tracks fail the whole listing.** `TranscriptList.build`
  (and therefore `list`/`fetch`) raises `YouTubeDataUnparsable` when any track
  lacks a valid language code or an HTTPS `baseUrl`, or when the player
  response has an unexpected structure. Previously a track without `baseUrl`
  was kept with an empty URL and failed only when fetched. The Python
  original also fails the whole listing in this case. (#24)
- The `InvalidVideoId` error message now describes the expected ID format. (#24)

### Added

- `GenericProxyConfig` to route the default HTTP client through an HTTP(S)
  proxy, with credentials redacted from `inspect`, `to_s` and `pp` output.
  Its `retries_when_blocked:` option sets the total number of listing attempts
  when YouTube blocks the request. (#24)
- `YouTubeTranscriptApi.new(max_retries:)` (default `0`, maximum `5`) to retry
  timeouts, connection failures and HTTP 500/502/503/504 with exponential
  backoff. Rate limits (429), bot challenges and proxies that refuse the
  tunnel with a 4xx status are not retried. (#24)
- Track and translation language names given as `simpleText` are now read. (#24)

### Changed

- HTTP status and Faraday error handling is shared by the watch page, player
  and transcript requests, with unchanged behavior. (#23)
- The gem now ships this changelog and declares `changelog_uri`.

## [0.3.0] - 2026-12-18

### Fixed

- `require "youtube_rb/transcript"` now loads the formatters, as the README
  shows. (#13)
- Empty, HTML or truncated transcript XML raises `YouTubeDataUnparsable`
  instead of returning an empty or partial transcript. (#14)
- `fetch_all(continue_on_error: true)` no longer stops on Faraday errors or
  invalid player JSON; they are reported as `YouTubeRequestFailed` or
  `YouTubeDataUnparsable`. (#15)
- SRT and WebVTT timestamps no longer print `1000` milliseconds when rounding
  carries into the next second. (#16)

### Changed

- The gem ships only `lib/`, `sig/`, `LICENSE` and `README.md`. (#17)

[0.4.0]: https://github.com/stadia/youtube-transcript-rb/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/stadia/youtube-transcript-rb/releases/tag/v0.3.0
