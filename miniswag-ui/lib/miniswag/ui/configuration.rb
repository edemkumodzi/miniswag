# frozen_string_literal: true

require 'active_support/security_utils'

module Miniswag
  module Ui
    class Configuration
      attr_reader :template_locations, :assets_root
      attr_accessor :basic_auth_enabled, :config_object, :oauth_config_object, :title

      def initialize
        root = (Rails.root if defined?(Rails) && Rails.respond_to?(:root)) || Dir.pwd
        @template_locations = [
          # preferred override location
          "#{root}/swagger/index.erb",
          # backwards compatible override location
          "#{root}/app/views/miniswag/ui/home/index.html.erb",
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
        @username = username
        @password = password
      end

      def authenticate(username, password)
        return false unless @username && @password && username && password

        ActiveSupport::SecurityUtils.secure_compare(@username, username) &
          ActiveSupport::SecurityUtils.secure_compare(@password, password)
      end

      # rubocop:disable Naming/AccessorMethodName
      def get_binding
        binding
      end
      # rubocop:enable Naming/AccessorMethodName
    end
  end
end
