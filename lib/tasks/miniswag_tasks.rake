# frozen_string_literal: true

namespace :miniswag do
  desc 'Generate OpenAPI spec files from Minitest integration tests'
  task swaggerize: :environment do
    pattern = ENV.fetch('PATTERN', 'test/integration/**/*_test.rb')
    files = Dir.glob(pattern)
    abort 'Miniswag: no test files matched PATTERN' if files.empty?

    # Run minitest with the matching pattern.
    # The miniswag plugin auto-generates specs after a green test run.
    # shortcut: ADDITIONAL_OPTS is split on whitespace; quoted args unsupported
    args = ['bin/rails', 'test', *files, *ENV.fetch('ADDITIONAL_OPTS', '').split]

    system(*args) || abort('Miniswag: Test run failed')
  end
end

task miniswag: ['miniswag:swaggerize']
