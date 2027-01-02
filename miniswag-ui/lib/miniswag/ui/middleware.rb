# frozen_string_literal: true

require 'rack'
require 'erb'
require 'active_support'
# Defines ERB::Util.json_escape on every supported version; core_ext/erb/util is absent in Rails 7.0.
require 'active_support/core_ext/string/output_safety'

module Miniswag
  module Ui
    class Middleware < Rack::Static
      def initialize(app, config)
        @config = config
        super(app, urls: [''], root: config.assets_root)
      end

      def call(env)
        if base_path?(env)
          redirect_uri = "#{env['SCRIPT_NAME'].chomp('/')}/index.html"
          return [301, { 'location' => redirect_uri }, []]
        end

        if index_path?(env)
          return [200, { 'content-type' => 'text/html', 'content-security-policy' => csp },
                  [render_template]]
        end

        super
      end

      private

      def base_path?(env)
        env['REQUEST_METHOD'] == 'GET' && env['PATH_INFO'] == '/'
      end

      def index_path?(env)
        env['REQUEST_METHOD'] == 'GET' && env['PATH_INFO'] == '/index.html'
      end

      def render_template
        filename = template_filename || raise('Miniswag: no Swagger UI template found')
        ERB.new(File.read(filename)).result(@config.get_binding)
      end

      def template_filename
        @config.template_locations.find { |filename| File.exist?(filename) }
      end

      def csp
        <<~POLICY.tr("\n", ' ')
          default-src 'self';
          img-src 'self' data: https://validator.swagger.io;
          font-src 'self' https://fonts.gstatic.com;
          style-src 'self' 'unsafe-inline' https://fonts.googleapis.com;
          script-src 'self' 'unsafe-inline';
        POLICY
      end
    end
  end
end
