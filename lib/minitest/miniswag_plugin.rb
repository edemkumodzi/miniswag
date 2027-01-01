# frozen_string_literal: true

require 'minitest'

module Minitest
  def self.plugin_miniswag_init(options)
    return unless defined?(Miniswag::Configuration)
    return if Miniswag.config.dry_run || options[:no_miniswag] || ENV['MINISWAG_DRY_RUN'] == '1'

    reporter << Miniswag::Reporter.new(options[:io], options)
  end

  def self.plugin_miniswag_options(opts, options)
    opts.on '--no-miniswag', 'Skip OpenAPI spec generation after test run' do
      options[:no_miniswag] = true
    end
  end
end

module Miniswag
  class Reporter < Minitest::StatisticsReporter
    def record(result)
      super
      @passed ||= {}
      @passed[[result.klass, result.name]] = true if result.passed? && !result.skipped?
    end

    def report
      super
      return unless passed?
      abort 'Miniswag: no API tests ran' if count == skips || Miniswag.registered_test_classes.empty?

      Miniswag.registered_test_classes.each do |klass|
        klass.miniswag_test_definitions.each do |definition|
          next if definition.dig(:response, :document) == false
          next if @passed[[klass.name, definition[:test_name]]]

          abort "Miniswag: incomplete run; missing #{klass.name}##{definition[:test_name]}"
        end
      end

      puts 'Miniswag: Generating OpenAPI specs...'
      require 'miniswag/openapi_generator'
      Miniswag::OpenapiGenerator.new.generate!
    end
  end
end
