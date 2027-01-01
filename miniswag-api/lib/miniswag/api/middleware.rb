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
        openapi_root = @config.resolve_openapi_root(env)
        return @app.call(env) if openapi_root.nil? || openapi_root.to_s.empty?

        # Sanitize the filename for directory traversal: expand it and
        # require it to be the root itself or strictly inside it (a bare
        # prefix check would also match sibling directories such as
        # "/app/openapi-evil" for root "/app/openapi").
        root = File.expand_path(openapi_root.to_s)
        filename = File.expand_path(File.join(root, env['PATH_INFO']))
        return @app.call(env) unless filename == root || filename.start_with?(root + File::SEPARATOR)

        if env['REQUEST_METHOD'] == 'GET' && File.file?(filename)
          begin
            openapi = parse_file(filename)
          rescue JSON::ParserError, Psych::SyntaxError => e
            return [500, { 'Content-Type' => 'text/plain' }, ["Miniswag: failed to parse #{env['PATH_INFO']}: #{e.message}"]]
          end
          @config.openapi_filter&.call(openapi, env)
          mime = Rack::Mime.mime_type(::File.extname(env['PATH_INFO']), 'text/plain')
          headers = { 'Content-Type' => mime }.merge(@config.openapi_headers || {})
          body = serialize_openapi(filename, openapi)

          return [200, headers, [body]]
        end

        @app.call(env)
      end

      private

      def yaml_file?(filename)
        /\.ya?ml\z/i.match?(filename)
      end

      def parse_file(filename)
        if yaml_file?(filename)
          YAML.safe_load(File.read(filename))
        else
          JSON.parse(File.read(filename))
        end
      end

      def serialize_openapi(filename, openapi)
        yaml_file?(filename) ? YAML.dump(openapi) : JSON.dump(openapi)
      end
    end
  end
end
