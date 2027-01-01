# frozen_string_literal: true

require 'json'
require 'yaml'
require 'rack/mime'

module Miniswag
  module Api
    class Middleware
      def initialize(app, config)
        @app = app
        @config = config
      end

      def call(env)
        return @app.call(env) unless env['REQUEST_METHOD'] == 'GET'

        filename = spec_file(@config.resolve_openapi_root(env), env['PATH_INFO'])
        return @app.call(env) unless filename

        yaml = filename.match?(/\.ya?ml\z/i)
        begin
          data = File.read(filename)
          openapi = yaml ? YAML.safe_load(data) : JSON.parse(data)
        rescue JSON::ParserError, Psych::Exception
          return [500, { 'content-type' => 'text/plain' }, ['Invalid OpenAPI document']]
        end
        @config.openapi_filter&.call(openapi, env)
        mime = Rack::Mime.mime_type(File.extname(filename), 'text/plain')
        headers = { 'content-type' => mime }.merge((@config.openapi_headers || {}).transform_keys(&:downcase))
        [200, headers, [yaml ? YAML.dump(openapi) : JSON.dump(openapi)]]
      end

      private

      def spec_file(root, path)
        return if root.to_s.empty? || path.split('/').include?('..')

        root = File.realpath(root)
        file = File.realpath(File.join(root, path))
        file if file.start_with?(File.join(root, '')) && File.file?(file)
      rescue Errno::ENOENT, Errno::ENOTDIR, Errno::ELOOP
        nil
      end
    end
  end
end
