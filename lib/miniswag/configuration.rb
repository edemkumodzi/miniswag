# frozen_string_literal: true

require 'active_support/core_ext/hash/keys'

module Miniswag
  class Configuration
    attr_accessor :openapi_root, :openapi_format,
                  :openapi_all_properties_required, :openapi_no_additional_properties

    def initialize
      @openapi_root = nil
      @openapi_specs = {}
      @openapi_format = :json
      @openapi_all_properties_required = false
      @openapi_no_additional_properties = false
    end

    # Normalize spec documents to symbol keys once here so the rest of the
    # codebase can assume symbol keys regardless of how the user wrote
    # their config. Filename keys stay as given.
    def openapi_specs=(specs)
      @openapi_specs = specs&.transform_values do |doc|
        doc.is_a?(Hash) ? doc.deep_symbolize_keys : doc
      end
    end

    attr_reader :openapi_specs

    def get_openapi_spec(name)
      if openapi_specs.nil? || openapi_specs.empty?
        raise ConfigurationError, 'No openapi_specs defined. See openapi_helper.rb'
      end
      return openapi_specs.values.first if name.nil?
      raise ConfigurationError, "Unknown openapi_spec '#{name}'" unless openapi_specs[name]

      openapi_specs[name]
    end

    def validate!
      if openapi_root.nil? || openapi_root.to_s.empty?
        raise ConfigurationError, 'No openapi_root provided. See openapi_helper.rb'
      end
      if openapi_specs.nil? || openapi_specs.empty?
        raise ConfigurationError, 'No openapi_specs defined. See openapi_helper.rb'
      end
      return if %i[json yaml].include?(openapi_format)

      raise ConfigurationError, "Unknown openapi_format '#{openapi_format}'"
    end
  end

  class ConfigurationError < StandardError; end
end
