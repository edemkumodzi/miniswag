# frozen_string_literal: true

require 'rack/auth/basic'
require 'uri'

module Miniswag
  module Ui
    # Extend Rack HTTP Basic Authentication, as per RFC 2617.
    # @api private
    class BasicAuth < ::Rack::Auth::Basic
      def call(env)
        return @app.call(env) unless env_matching_path(env)

        super(env)
      end

      private

      def env_matching_path(env)
        path = File.expand_path(env.fetch('PATH_INFO'), '/').split('/')[1]
        return false unless path

        Array(Miniswag::Ui.config.config_object[:urls]).any? do |endpoint|
          segment = URI.parse(endpoint.fetch(:url)).path.to_s.split('/').reject(&:empty?).first
          path.casecmp?(segment) if segment
        end
      end
    end
  end
end
