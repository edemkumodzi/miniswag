# frozen_string_literal: true

require 'action_dispatch/testing/integration'
require 'miniswag/dsl'
require 'miniswag/request_factory'
require 'miniswag/response_validator'

module Miniswag
  class TestCase < ActionDispatch::IntegrationTest
    extend DSL

    # Minitest may not have been loaded yet when miniswag itself was
    # required (e.g. at app boot); register the spec-generation plugin now
    # that the test stack is up. Guarded because this file can load while
    # miniswag.rb is still mid-require (ActionController already loaded
    # fires the Railtie's on_load hook immediately); the end of miniswag.rb
    # then registers the plugin itself.
    Miniswag.register_minitest_plugin! if Miniswag.respond_to?(:register_minitest_plugin!)

    class << self
      # Ensure subclasses get their own context stack and definitions
      def inherited(subclass)
        super
        subclass.instance_variable_set(:@_miniswag_context_stack, [])
        subclass.instance_variable_set(:@_miniswag_test_definitions, [])
        subclass.instance_variable_set(:@_miniswag_openapi_spec_name, nil)
      end
    end
  end
end
