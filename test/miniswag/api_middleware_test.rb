# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require_relative '../../miniswag-api/lib/miniswag/api/middleware'
require_relative '../../miniswag-api/lib/miniswag/api/configuration'

class ApiMiddlewareTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @config = Miniswag::Api::Configuration.new
    @config.openapi_root = File.join(@dir, 'docs')
    Dir.mkdir(@config.openapi_root)
    @app = Miniswag::Api::Middleware.new(->(_) { [404, {}, []] }, @config)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_yaml_filter_and_custom_headers
    File.write(File.join(@config.openapi_root, 'a.yml'), "openapi: 3.0.1\n")
    @config.openapi_filter = ->(doc, env) { doc['path'] = env['PATH_INFO'] }
    @config.openapi_headers = { 'Content-Type' => 'application/yaml' }
    status, headers, body = get('/a.yml')
    assert_equal 200, status
    assert_equal 'application/yaml', headers['content-type']
    assert_equal '/a.yml', YAML.safe_load(body.join)['path']
  end

  def test_only_serves_files_below_root
    outside = File.join(@dir, 'docs-private.json')
    File.write(outside, '{}')
    File.write(File.join(@config.openapi_root, 'local.json'), '{}')
    File.symlink(outside, File.join(@config.openapi_root, 'link.json'))
    %w[/../docs-private.json /../docs/local.json /link.json /missing.json].each { |path| assert_equal 404, get(path).first }
  end

  def test_malformed_documents_do_not_echo_the_file
    %w[a.json b.yaml].each do |name|
      File.write(File.join(@config.openapi_root, name), '[private')
      status, _, body = get("/#{name}")
      assert_equal 500, status
      refute_includes body.join, 'private'
    end
  end

  private

  def get(path)
    @app.call('REQUEST_METHOD' => 'GET', 'PATH_INFO' => path)
  end
end
