# frozen_string_literal: true

require 'action_dispatch/testing/integration'
require 'miniswag/dsl'
require 'miniswag/request_factory'
require 'miniswag/response_validator'

# Minitest 6 requires explicit plugin loading.
Minitest.load :miniswag if Minitest::VERSION.to_i >= 6 && !Minitest.extensions.include?('miniswag')

module Miniswag
  class TestCase < ActionDispatch::IntegrationTest
    extend DSL

    private

    def execute_miniswag_request(definition, values)
      values = @_miniswag_params.merge(values) if @_miniswag_params.is_a?(Hash)
      request = RequestFactory.new(definition, values).build_request
      send(request[:verb], request[:path], params: request[:payload], headers: request[:headers])
      ResponseValidator.new.validate!(definition, response)
      assert_equal definition[:response][:code].to_s, response.code
    end
  end
end
