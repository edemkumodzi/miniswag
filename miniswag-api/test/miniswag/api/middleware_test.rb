# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'fileutils'
require 'json'
require 'yaml'
require 'miniswag/api/configuration'
require 'miniswag/api/middleware'

class MiddlewareTest < Minitest::Test
  NOT_FOUND = ->(_env) { [404, { 'Content-Type' => 'text/plain' }, ['not found']] }

  def setup
    @tmpdir = Dir.mktmpdir('miniswag_api_test')
    @root = File.join(@tmpdir, 'openapi')
    FileUtils.mkdir_p(@root)
    File.write(File.join(@root, 'openapi.json'), JSON.generate('openapi' => '3.0.1'))
    File.write(File.join(@root, 'openapi.yaml'), "openapi: 3.0.1\n")
    @config = Miniswag::Api::Configuration.new
    @config.openapi_root = @root
    @middleware = Miniswag::Api::Middleware.new(NOT_FOUND, @config)
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def call(path, method: 'GET')
    @middleware.call('PATH_INFO' => path, 'REQUEST_METHOD' => method)
  end

  def test_serves_json_file
    status, headers, body = call('/openapi.json')
    assert_equal 200, status
    assert_equal 'application/json', headers['Content-Type']
    assert_equal({ 'openapi' => '3.0.1' }, JSON.parse(body.join))
  end

  def test_serves_yaml_file
    status, _headers, body = call('/openapi.yaml')
    assert_equal 200, status
    assert_equal({ 'openapi' => '3.0.1' }, YAML.safe_load(body.join))
  end

  def test_applies_openapi_filter
    @config.openapi_filter = ->(doc, _env) { doc['filtered'] = true }
    _status, _headers, body = call('/openapi.json')
    assert_equal true, JSON.parse(body.join)['filtered']
  end

  def test_blocks_sibling_directory_sharing_the_root_prefix
    sibling = File.join(@tmpdir, 'openapi_secret')
    FileUtils.mkdir_p(sibling)
    File.write(File.join(sibling, 'secret.json'), '{}')

    status, _, _ = call('/../openapi_secret/secret.json')
    assert_equal 404, status
  end

  def test_blocks_parent_directory_traversal
    status, _, _ = call('/../../../etc/passwd')
    assert_equal 404, status
  end

  def test_non_get_requests_pass_through
    status, _, _ = call('/openapi.json', method: 'POST')
    assert_equal 404, status
  end

  def test_missing_files_pass_through
    status, _, _ = call('/nope.json')
    assert_equal 404, status
  end

  def test_unconfigured_root_passes_through
    @config.openapi_root = nil
    status, _, _ = call('/openapi.json')
    assert_equal 404, status
  end
end