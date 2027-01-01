# frozen_string_literal: true

require 'test_helper'

$LOAD_PATH.unshift File.expand_path('../miniswag-ui/lib', __dir__)
require 'miniswag/ui'
require 'miniswag/ui/middleware'
require 'miniswag/ui/basic_auth'

class UiMiddlewareTest < Minitest::Test
  OK_APP = ->(_env) { [200, { 'Content-Type' => 'text/plain' }, ['ok']] }

  def setup
    Miniswag::Ui.instance_variable_set(:@config, Miniswag::Ui::Configuration.new)
    @middleware = Miniswag::Ui::Middleware.new(OK_APP, Miniswag::Ui.config)
  end

  def get(path, method = 'GET', env = {})
    @middleware.call(env.merge('REQUEST_METHOD' => method, 'PATH_INFO' => path, 'SCRIPT_NAME' => ''))
  end

  def test_redirects_root_to_index
    status, headers, = get('/')

    assert_equal 301, status
    assert_equal '/index.html', headers['Location']
  end

  def test_renders_index_html
    status, headers, body = get('/index.html')

    assert_equal 200, status
    assert_equal 'text/html', headers['Content-Type']
    assert_includes headers['Content-Security-Policy'], "default-src 'self'"
    html = body.first
    assert_includes html, 'Miniswag API Documentation'
    assert_includes html, 'swagger-ui'
  end

  def test_serves_vendored_assets
    status, _headers, = get('/swagger-ui.css')

    assert_equal 200, status
  end

  def test_returns_405_for_non_get
    # Rack::Static answers non-GET requests under its urls itself
    assert_equal 405, get('/', 'POST').first
  end

  def test_returns_404_for_unknown_paths
    assert_equal 404, get('/nope.js').first
  end
end

class UiBasicAuthTest < Minitest::Test
  OK_APP = ->(_env) { [200, { 'Content-Type' => 'text/plain' }, ['ok']] }

  def setup
    Miniswag::Ui.instance_variable_set(:@config, Miniswag::Ui::Configuration.new)
    config = Miniswag::Ui.config
    config.openapi_endpoint '/api-docs/v1/openapi.json', 'API V1'
    config.basic_auth_credentials 'user', 'pass'
    @middleware = Miniswag::Ui::BasicAuth.new(OK_APP) do |username, password|
      config.config_object[:basic_auth].values == [username, password]
    end
  end

  def get(path, headers = {})
    @middleware.call(headers.merge('REQUEST_METHOD' => 'GET', 'PATH_INFO' => path))
  end

  def credentials
    { 'HTTP_AUTHORIZATION' => "Basic #{['user:pass'].pack('m0')}" }
  end

  def test_challenges_unauthenticated_request_on_mount_path
    status, headers, = get('/api-docs')

    assert_equal 401, status
    # Rack 3 lowercases header keys, Rack 2 does not
    assert headers.keys.map(&:downcase).include?('www-authenticate')
  end

  def test_passes_authenticated_request
    assert_equal 'ok', get('/api-docs', credentials).last.first
  end

  def test_rejects_wrong_credentials
    bad = { 'HTTP_AUTHORIZATION' => "Basic #{['user:wrong'].pack('m0')}" }

    assert_equal 401, get('/api-docs', bad).first
  end

  def test_does_not_auth_requests_outside_configured_paths
    assert_equal 'ok', get('/elsewhere').last.first
  end

  def test_relative_endpoint_url_still_matches_mount_path
    # Matching is by second path segment, so "../api-docs/..." protects the
    # UI mounted at /api-docs just like the absolute form does.
    Miniswag::Ui.config.openapi_endpoint '../api-docs/v2/openapi.json', 'API V2'

    assert_equal 401, get('/api-docs').first
  end
end