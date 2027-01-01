# frozen_string_literal: true

module Miniswag
  module Ui
    class Configuration
      attr_reader :template_locations, :assets_root
      attr_accessor :basic_auth_enabled, :config_object, :oauth_config_object, :title

      def initialize
        # Anchored to Rails.root when available; falling back to the
        # process cwd (the old Rack::Directory.new('').root behaviour)
        # made override lookup depend on when config was first touched.
        base = if defined?(::Rails) && ::Rails.respond_to?(:root) && ::Rails.root
                 ::Rails.root.to_s
               else
                 Dir.pwd
               end
        @template_locations = [
          # preferred override location
          "#{base}/swagger/index.erb",
          # backwards compatible override location
          "#{base}/app/views/miniswag/ui/home/index.html.erb",
          # default location
          File.expand_path('index.erb', __dir__)
        ]
        @assets_root = File.expand_path('../../../vendor/swagger-ui-dist', __dir__)
        @config_object = {}
        @oauth_config_object = {}
        @basic_auth_enabled = false
        @title = 'Miniswag API Documentation'
      end

      def openapi_endpoint(url, name)
        @config_object[:urls] ||= []
        @config_object[:urls] << { url: url, name: name }
      end

      def basic_auth_credentials(username, password)
        @config_object[:basic_auth] = { username: username, password: password }
      end

      # rubocop:disable Naming/AccessorMethodName
      def get_binding
        binding
      end
      # rubocop:enable Naming/AccessorMethodName
    end
  end
end
