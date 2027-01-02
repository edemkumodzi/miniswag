# frozen_string_literal: true

require 'shellwords'

namespace :miniswag do
  desc 'Generate OpenAPI spec files from Minitest integration tests'
  task swaggerize: :environment do
    pattern = ENV.fetch('PATTERN', 'test/integration/**/*_test.rb')
    files = Dir.glob(pattern)
    abort "Miniswag: no tests matched #{pattern}" if files.empty?

    options = Shellwords.split(ENV.fetch('ADDITIONAL_OPTS', ''))
    env = { 'MINISWAG_DRY_RUN' => ENV.fetch('MINISWAG_DRY_RUN', '0') }
    system(env, 'bin/rails', 'test', *files, *options) || abort('Miniswag: Test run failed')
  end
end

task miniswag: ['miniswag:swaggerize']
