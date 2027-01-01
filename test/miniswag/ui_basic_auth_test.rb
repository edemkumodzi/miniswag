# frozen_string_literal: true

require 'test_helper'
require 'miniswag/ui/basic_auth'

# Loading this file at all is a regression guard: it previously contained
# invalid `&.[1]` syntax that made miniswag-ui fail to load.
class UiBasicAuthTest < Minitest::Test
  def setup
    @auth = Miniswag::Ui::BasicAuth.new(->(_env) { [200, {}, ['ok']] })
  end

  def test_base_path_extracts_first_segment
    assert_equal 'api-docs', @auth.send(:base_path, '/api-docs/v1/openapi.json')
  end

  def test_base_path_is_nil_safe
    assert_nil @auth.send(:base_path, nil)
  end
end
