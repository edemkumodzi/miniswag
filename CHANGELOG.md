# Changelog

## Unreleased

- **Generation is opt-in.** Use `bin/rails miniswag:swaggerize` or set
  `MINISWAG_DRY_RUN=0` for a complete test run. Ordinary test runs no longer
  replace specifications. Each targeted file is replaced atomically.
- Support Ruby 4.1 with JSON 3 and explicitly load the plugin on Minitest 6.
- Preserve configured media examples, normalize request and response schemas,
  and report duplicate test names or missing media types.
- Encode path values, distinguish parameter locations and validate JSON bodies
  and scalar response headers.
- Keep Basic Auth credentials out of Swagger UI's HTML. Rotate credentials
  that may have been served by earlier versions. The generated UI now requests
  the default JSON specification.
