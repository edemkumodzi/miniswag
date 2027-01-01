# Changelog

## Unreleased

### Ruby 4.1

- Require `json-schema >= 6.2`: 6.1 passes `quirks_mode:` to `JSON.parse`,
  which was removed in json 3.x (the default JSON gem on Ruby 4.1).
- Explicit `require 'uri'` / `'erb'` / `'shellwords'` where they were
  previously loaded transitively.
- CI and release matrices now include Ruby 4.1.

### Fixed

- `miniswag-api` middleware: directory traversal via sibling directories
  sharing the root prefix (e.g. `/app/openapi-evil` vs root `/app/openapi`).
  Malformed spec files now return 500 instead of raising.
- `RequestFactory`: `application/json; charset=utf-8` is now recognized as
  JSON; query parameters without a `schema:` no longer crash; unsupported
  query styles raise instead of silently producing corrupted query strings;
  missing required headers raise instead of being sent empty.
- `DSL`: context stack is restored when a block raises; duplicate
  `run_test!` names are rejected; `parameter` no longer mutates the caller's
  hash. `miniswag_test_definitions` is now available on any class extending
  `Miniswag::DSL`.
- `OpenapiGenerator`: `generate!` no longer mutates stored test definitions
  or the configured specs, so it can be called repeatedly; a response
  `:schema` without a declared media type (`produces`) now raises
  `ConfigurationError` instead of silently emitting an invalid Response
  Object; generated paths/response codes are symbolized so they merge
  with pre-defined paths in the configured spec instead of duplicating.
- `ResponseValidator`: flat header `nullable:` is honored; non-JSON response
  bodies raise `UnexpectedResponse` instead of leaking `JSON::ParserError`.
- `miniswag-ui`: template lookup is anchored to `Rails.root` instead of the
  process working directory; the index template escapes the title and embeds
  config JSON safely.
- `Configuration`: spec documents are normalized to symbol keys on
  assignment; `get_openapi_spec` raises when no specs are defined instead
  of returning `nil`. Removed the unused `dry_run` setting.

## 0.2.3

- Initial public release (see git history).
