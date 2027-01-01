# frozen_string_literal: true

require 'miniswag/ui/middleware'
require 'miniswag/ui/basic_auth'

module Miniswag
  module Ui
    class Engine < ::Rails::Engine
      isolate_namespace Miniswag::Ui

      initializer 'miniswag-ui.initialize', after: :load_config_initializers do |app|
        config = Miniswag::Ui.config
        if config.basic_auth_enabled
          # The UI and the documented endpoints can have different mount points.
          middleware.use Rack::Auth::Basic, 'Miniswag', &config.method(:authenticate)
          app.middleware.use BasicAuth, 'Miniswag', &config.method(:authenticate)
        end
        middleware.use Middleware, config
      end
    end
  end
end
