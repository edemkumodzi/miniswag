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
        # Match the mount as routed, before any filesystem path normalization.
        request = Rack::Request.new(env)
        mount = request.path_info.split('/').find { |part| !part.empty? }
        return false unless mount

        Array(Miniswag::Ui.config.config_object[:urls]).any? do |endpoint|
          url = URI.parse(endpoint.fetch(:url))
          next false if url.host && !url.host.casecmp?(request.host)
          next false if url.port && url.port != request.port

          segment = url.path.to_s.split('/').find { |part| !part.empty? }
          segment && mount.casecmp?(segment)
        end
      end
    end
  end
end
