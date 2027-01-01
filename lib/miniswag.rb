# frozen_string_literal: true

require 'miniswag/version'
require 'miniswag/configuration'
# NOTE: miniswag/test_case is loaded by the Railtie once ActionController has
# booted. It cannot be required here because action_dispatch/testing/integration
# depends on the full Rails testing stack and is unavailable outside a Rails app.
require 'miniswag/railtie' if defined?(Rails::Railtie)

module Miniswag
  class << self
    def configure
      yield(config)
    end

    def config
      @config ||= Configuration.new
    end

    # Reset configuration (useful for testing)
    def reset!
      @config = nil
      @registered_test_classes = nil
    end

    # Registry of test classes that have miniswag test definitions.
    # Used by OpenapiGenerator to collect all metadata.
    def register_test_class(klass)
      registered_test_classes << klass unless registered_test_classes.include?(klass)
    end

    def registered_test_classes
      @registered_test_classes ||= []
    end

    # Register the Minitest plugin that regenerates OpenAPI specs after test
    # runs. Minitest 6 no longer auto-loads plugins from installed gems
    # (Minitest 5 does), so we register it explicitly. If Minitest is not
    # loaded yet when miniswag is required, Miniswag::TestCase registers it
    # once the test stack is up.
    def register_minitest_plugin!
      return unless defined?(Minitest) && Minitest.respond_to?(:register_plugin)

      require 'minitest/miniswag_plugin'
      Minitest.register_plugin('miniswag') unless Minitest.extensions.include?('miniswag')
    end
  end
end

Miniswag.register_minitest_plugin!
