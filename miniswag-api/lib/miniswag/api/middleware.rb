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
        path = env['PATH_INFO']
        # Fail closed when no root is configured: an unset root would
        # expand to the working directory and serve arbitrary app files.
        root = @config.resolve_openapi_root(env)
        return @app.call(env) if root.nil? || root.to_s.empty?

        # Sanitize the filename for directory traversal by expanding, and
        # ensuring it stays inside the root directory. The trailing separator
        # keeps sibling directories (e.g. /app/openapi_secret when the root
        # is /app/openapi) from passing the prefix check.
        openapi_root = File.expand_path(root.to_s)
        filename = File.expand_path(File.join(openapi_root, path))
        return @app.call(env) unless filename.start_with?("#{openapi_root}#{File::SEPARATOR}")

        if env['REQUEST_METHOD'] == 'GET' && File.file?(filename)
          openapi = parse_file(filename)
          @config.openapi_filter&.call(openapi, env)
          mime = Rack::Mime.mime_type(::File.extname(path), 'text/plain')
          headers = { 'Content-Type' => mime }.merge(@config.openapi_headers || {})
          body = unload_openapi(filename, openapi)

          return [200, headers, [body]]
        end

        @app.call(env)
      end

      private

      def parse_file(filename)
        if /\.ya?ml$/.match?(filename)
          YAML.safe_load(File.read(filename))
        else
          JSON.parse(File.read(filename))
        end
      end

      def unload_openapi(filename, openapi)
        if /\.ya?ml$/.match?(filename)
          YAML.dump(openapi)
        else
          JSON.dump(openapi)
        end
      end
    end
  end
end
