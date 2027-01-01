# frozen_string_literal: true

require 'test_helper'
require 'miniswag/api/middleware'
require 'tmpdir'
require 'json'
require 'yaml'

class ApiMiddlewareTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir('miniswag_api_root')
    @sibling = "#{@root}-evil"
    FileUtils.mkdir_p(@sibling)
    File.write(File.join(@root, 'v1.json'), JSON.dump({ 'openapi' => '3.0.1' }))
    File.write(File.join(@root, 'v1.yaml'), YAML.dump({ 'openapi' => '3.0.1' }))
    File.write(File.join(@root, 'broken.json'), '{not json')
    File.write(File.join(@sibling, 'secret.json'), JSON.dump({ 'secret' => true }))

    root = @root
    config = Object.new
    config.define_singleton_method(:resolve_openapi_root) { |_env| root }
    config.define_singleton_method(:openapi_filter) { nil }
    config.define_singleton_method(:openapi_headers) { {} }
    @middleware = Miniswag::Api::Middleware.new(->(_env) { [404, {}, ['app']] }, config)
  end

  def teardown
    FileUtils.rm_rf(@root)
    FileUtils.rm_rf(@sibling)
  end

  def call(path, method: 'GET')
    @middleware.call({ 'PATH_INFO' => path, 'REQUEST_METHOD' => method })
  end

  def test_serves_json_file
    status, headers, body = call('/v1.json')
    assert_equal 200, status
    assert_equal 'application/json', headers['Content-Type']
    assert_equal({ 'openapi' => '3.0.1' }, JSON.parse(body.join))
  end

  def test_serves_yaml_file
    status, _headers, body = call('/v1.yaml')
    assert_equal 200, status
    assert_equal({ 'openapi' => '3.0.1' }, YAML.safe_load(body.join))
  end

  def test_sibling_prefix_traversal_falls_through
    status, _headers, body = call('/../v1.json')
    assert_equal 404, status
    status, _headers, body = call("/../#{File.basename(@sibling)}/secret.json")
    assert_equal 404, status
    refute_includes body.join, 'secret'
  end

  def test_parent_traversal_falls_through
    status, _headers, _body = call('/../../etc/passwd')
    assert_equal 404, status
  end

  def test_missing_file_falls_through
    status, _headers, _body = call('/nope.json')
    assert_equal 404, status
  end

  def test_non_get_falls_through
    status, _headers, _body = call('/v1.json', method: 'POST')
    assert_equal 404, status
  end

  def test_malformed_file_returns_500
    status, _headers, body = call('/broken.json')
    assert_equal 500, status
    assert_includes body.join, 'failed to parse'
  end
end
