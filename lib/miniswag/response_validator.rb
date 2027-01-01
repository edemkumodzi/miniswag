# frozen_string_literal: true

require 'active_support/core_ext/enumerable'
require 'active_support/core_ext/hash/keys'
require 'active_support/core_ext/hash/slice'
require 'json-schema'
require 'json'
require 'miniswag/extended_schema'

module Miniswag
  class ResponseValidator
    def initialize(config = Miniswag.config)
      @config = config
    end

    def validate!(metadata, response)
      openapi_spec = @config.get_openapi_spec(metadata[:openapi_spec])
      validate_code!(metadata, response)
      validate_headers!(metadata, response.headers)
      validate_body!(metadata, openapi_spec, response)
    end

    private

    def validate_code!(metadata, response)
      expected = metadata[:response][:code].to_s
      return if response.code == expected

      raise UnexpectedResponse,
            "Expected response code '#{response.code}' to match '#{expected}'\n" \
              "Response body: #{response.body}"
    end

    def validate_headers!(metadata, headers)
      header_schemas = metadata[:response][:headers] || {}
      header_schemas.each do |name, attributes|
        attributes = attributes.deep_symbolize_keys
        unless headers.include?(name.to_s)
          next if attributes[:required] == false

          raise UnexpectedResponse, "Expected response header #{name} to be present"
        end

        value = headers[name.to_s]
        schema = attributes.fetch(:schema, attributes)
        if value.nil?
          next if schema[:nullable] || attributes[:nullable]

          raise UnexpectedResponse, "Expected response header #{name} to not be null"
        end
        type = schema[:type].to_s
        next unless %w[string integer number boolean].include?(type)

        data = type == 'string' ? value.to_s : JSON.parse(value.to_s)
        errors = JSON::Validator.fully_validate(schema, data, parse_data: false)
        raise UnexpectedResponse, "Invalid header #{name}: #{errors.join(', ')}" if errors.any?
      rescue JSON::ParserError
        raise UnexpectedResponse, "Expected response header #{name} to be #{type}"
      end
    end

    def validate_body!(metadata, openapi_spec, response)
      response_schema = metadata[:response][:schema]
      return if response_schema.nil?

      media = response.headers['Content-Type'] || (metadata.dig(:operation, :produces) || openapi_spec[:produces])&.first
      json = json_media?(media)
      data = json ? JSON.parse(response.body) : response.body
      schemas = { components: openapi_spec[:components] }
      validation_schema = response_schema
                          .merge('$schema' => 'http://tempuri.org/miniswag/extended_schema')
                          .merge(schemas)
      validation_options = {
        parse_data: false,
        allPropertiesRequired: metadata.fetch(:openapi_all_properties_required,
                                              @config.openapi_all_properties_required),
        noAdditionalProperties: metadata.fetch(:openapi_no_additional_properties,
                                               @config.openapi_no_additional_properties)
      }
      errors = JSON::Validator.fully_validate(validation_schema, data, validation_options)
      return unless errors.any?

      raise UnexpectedResponse,
            "Expected response body to match schema: #{errors.join("\n")}\n" \
            "Response body: #{json ? JSON.pretty_generate(data) : data.inspect}"
    rescue JSON::ParserError
      raise UnexpectedResponse, "Expected valid JSON\nResponse body: #{response.body}"
    end

    # A response without any declared media type is assumed to be JSON.
    def json_media?(media)
      type = media.to_s.partition(';').first.to_s.strip.downcase
      type.empty? || type.match?(%r{\A(application|text)/(.+\+)?json\z})
    end
  end

  class UnexpectedResponse < StandardError; end
end
