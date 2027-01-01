# frozen_string_literal: true

require 'action_dispatch/testing/integration'
require 'miniswag/dsl'
require 'miniswag/request_factory'
require 'miniswag/response_validator'

module Miniswag
  class TestCase < ActionDispatch::IntegrationTest
    extend DSL
  end
end
