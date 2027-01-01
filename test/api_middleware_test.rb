# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'json'
require 'yaml'

$LOAD_PATH.unshift File.expand_path('../miniswag-api/lib', __dir__)
require 'miniswag/api/configuration'
require 'miniswag/api/middleware'

class ApiMiddlewareTest < Minitest::Test
  NOT_FOUND = ->(_env) { [404, { 'Content-Type' => 'text/plain' }, ['not found']] }

  def setup
    @tmpdir = Dir.mktmpdir('miniswag_api_test')
    @config = Miniswag::Api::Configuration.new
    @config.openapi_root = @tmpdir
    @middleware = Miniswag::Api::Middleware.new(NOT_FOUND, @config)
  end

  def teardown
    FileUtils.rm_rf(@tmpdir) if @tmpdir
  end

  def get(path, method = 'GET')
    @middleware.call('REQUEST_METHOD' => method, 'PATH_INFO' => path)
  end

  def test_serves_json_file
    File.write(File.join(@tmpdir, 'openapi.json'), JSON.dump({ 'openapi' => '3.0.1' }))

    status, headers, body = get('/openapi.json')

    assert_equal 200, status
    assert_equal 'application/json', headers['Content-Type']
    assert_equal({ 'openapi' => '3.0.1' }, JSON.parse(body.first))
  end

  def test_serves_yaml_file
    File.write(File.join(@tmpdir, 'openapi.yaml'), YAML.dump({ 'openapi' => '3.0.1' }))

    status, _headers, body = get('/openapi.yaml')

    assert_equal 200, status
    assert_equal({ 'openapi' => '3.0.1' }, YAML.safe_load(body.first))
  end

  def test_passes_through_non_get
    File.write(File.join(@tmpdir, 'openapi.json'), '{}')

    assert_equal 404, get('/openapi.json', 'POST').first
  end

  def test_passes_through_missing_file
    assert_equal 404, get('/nope.json').first
  end

  def test_fails_closed_when_root_unset
    # An unset root must not expand to the working directory and serve
    # arbitrary app files.
    @config.openapi_root = nil

    assert_equal 404, get('/openapi.json').first
  end

  def test_blocks_directory_traversal
    FileUtils.mkdir_p(File.join(@tmpdir, 'docs'))
    @config.openapi_root = File.join(@tmpdir, 'docs')
    FileUtils.mkdir_p(File.join(@tmpdir, 'docs_secret'))
    File.write(File.join(@tmpdir, 'docs_secret', 'secret.json'), '{"secret":true}')

    # Sibling directory that shares the root as a string prefix must not be served
    assert_equal 404, get('/../docs_secret/secret.json').first
  end

  def test_serves_file_inside_root
    FileUtils.mkdir_p(File.join(@tmpdir, 'docs'))
    File.write(File.join(@tmpdir, 'docs', 'openapi.json'), '{}')
    @config.openapi_root = File.join(@tmpdir, 'docs')

    assert_equal 200, get('/openapi.json').first
  end

  def test_openapi_filter_applied
    File.write(File.join(@tmpdir, 'openapi.json'), '{"openapi":"3.0.1"}')
    @config.openapi_filter = ->(openapi, _env) { openapi['host'] = 'example.com' }

    _status, _headers, body = get('/openapi.json')

    assert_equal 'example.com', JSON.parse(body.first)['host']
  end

  def test_openapi_headers_merged
    File.write(File.join(@tmpdir, 'openapi.json'), '{}')
    @config.openapi_headers = { 'Cache-Control' => 'no-store' }

    _status, headers, _body = get('/openapi.json')

    assert_equal 'no-store', headers['Cache-Control']
  end
end