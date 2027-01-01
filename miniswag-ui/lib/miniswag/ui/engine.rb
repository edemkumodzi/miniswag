# frozen_string_literal: true

require 'miniswag/ui/middleware'
require 'miniswag/ui/basic_auth'

module Miniswag
  module Ui
    class Engine < ::Rails::Engine
      isolate_namespace Miniswag::Ui

      initializer 'miniswag-ui.initialize' do |app|
        middleware.use Miniswag::Ui::Middleware, Miniswag::Ui.config

        if Miniswag::Ui.config.basic_auth_enabled
          c = Miniswag::Ui.config
          # Auth is matched by comparing the first path segment of the
          # request against the first segment of each configured endpoint
          # URL, so a relative URL can never match and would silently
          # leave the UI unprotected.
          unless c.config_object[:urls].to_a.any? { |endpoint| endpoint[:url].to_s.start_with?('/') }
            raise ArgumentError,
                  'Miniswag::Ui basic auth needs at least one openapi_endpoint with an ' \
                  'absolute path, e.g. c.openapi_endpoint("/api-docs/v1/openapi.json", "API V1")'
          end
          app.middleware.use Miniswag::Ui::BasicAuth do |username, password|
            c.config_object[:basic_auth].values == [username, password]
          end
        end
      end
    end
  end
end
