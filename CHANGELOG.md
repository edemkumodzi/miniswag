# Changelog

## 0.3.0

- **Generation is opt-in.** Use `bin/rails miniswag:swaggerize` or set
  `MINISWAG_DRY_RUN=0` for a complete test run. Ordinary test runs no longer
  replace specifications. Each targeted file is replaced atomically.
- Support Ruby 4.1 with JSON 3 and explicitly load the plugin on Minitest 6.
- Preserve configured media examples, normalize request and response schemas,
  and report duplicate test names or request bodies without a media type.
- Response schemas without `produces` use the response's own or configured media
  types, or `application/json`, instead of being dropped.
- Support the `type:` shorthand for query parameters, including arrays and objects.
  Shorthand schema fields such as `items` and `minimum` are documented under `schema`.
- Omit credentials that a test does not provide, so 401 responses can be tested.
  Headers declared with `required: true` must still be provided.
- Raise when a test expecting a 2xx response omits a required query parameter.
  Tests for other responses, such as 400 or 422, may still omit it.
- Raise a clear error when a response `schema` is not a Hash.
- Encode path values, distinguish parameter locations and validate JSON bodies
  and scalar response headers. Non-JSON bodies are validated as strings.
- Keep Basic Auth credentials out of Swagger UI's HTML. Rotate credentials
  that may have been served by earlier versions. The generated UI now requests
  the default JSON specification.
- Basic Auth now protects every specification served by `miniswag-api`, on any
  host or port, including those not listed in the UI.
