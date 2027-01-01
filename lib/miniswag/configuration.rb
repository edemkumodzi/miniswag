# frozen_string_literal: true

require 'active_support/core_ext/hash/keys'

module Miniswag
  class Configuration
    attr_reader :openapi_specs
    attr_accessor :openapi_root, :openapi_format,
                  :openapi_all_properties_required, :openapi_no_additional_properties,
                  :dry_run

    def initialize
      @openapi_root = nil
      @openapi_specs = {}
      @openapi_format = :json
      @openapi_all_properties_required = false
      @openapi_no_additional_properties = false
      @dry_run = ENV['MINISWAG_DRY_RUN'] != '0'
    end

    def openapi_specs=(specs)
      @openapi_specs = specs&.transform_values(&:deep_symbolize_keys)
    end

    def get_openapi_spec(name)
      raise ConfigurationError, 'No openapi_specs defined. See openapi_helper.rb' unless openapi_specs&.any?

      openapi_specs.fetch(name || openapi_specs.keys.first) do
        raise ConfigurationError, "Unknown openapi_spec '#{name}'"
      end
    end

    def validate!
      raise ConfigurationError, 'No openapi_root provided. See openapi_helper.rb' if openapi_root.to_s.empty?

      get_openapi_spec(nil)
      return if %i[json yaml].include?(openapi_format)

      raise ConfigurationError, "Unknown openapi_format '#{openapi_format}'"
    end
  end

  class ConfigurationError < StandardError; end
end
