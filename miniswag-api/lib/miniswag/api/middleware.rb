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
        openapi_root = @config.resolve_openapi_root(env)
        return @app.call(env) if openapi_root.nil? || openapi_root.to_s.empty?

        # Expand the root so the prefix check compares like with like, and
        # require a separator after it so a sibling directory sharing the
        # root's name ("/openapi" vs "/openapi_secret") can't be reached.
        root = File.expand_path(openapi_root.to_s)
        filename = File.expand_path(File.join(root, path))
        prefix = root.end_with?(File::SEPARATOR) ? root : "#{root}#{File::SEPARATOR}"
        return @app.call(env) unless filename.start_with?(prefix)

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
