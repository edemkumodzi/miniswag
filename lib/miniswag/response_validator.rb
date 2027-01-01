# frozen_string_literal: true

require 'active_support/core_ext/enumerable'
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
      validate_body!(metadata, openapi_spec, response.body)
    end

    private

    def validate_code!(metadata, response)
      expected = metadata[:response][:code].to_s
      return unless response.code != expected

      raise UnexpectedResponse,
            "Expected response code '#{response.code}' to match '#{expected}'\n" \
              "Response body: #{response.body}"
    end

    def validate_headers!(metadata, headers)
      header_schemas = metadata[:response][:headers] || {}
      header_schemas.each do |name, attributes|
        # `nullable` may live under :schema or flat on the header itself
        # (the DSL accepts both forms).
        is_nullable = attributes.dig(:schema, :nullable) || attributes[:nullable]
        is_required = attributes[:required].nil? || attributes[:required]

        if !headers.include?(name.to_s) && is_required
          raise UnexpectedResponse, "Expected response header #{name} to be present"
        end

        if headers.include?(name.to_s) && headers[name.to_s].nil? && !is_nullable
          raise UnexpectedResponse, "Expected response header #{name} to not be null"
        end
      end
    end

    def validate_body!(metadata, openapi_spec, body)
      response_schema = metadata[:response][:schema]
      return if response_schema.nil?

      schemas = { components: openapi_spec[:components] }
      validation_schema = response_schema
                          .merge('$schema' => 'http://tempuri.org/miniswag/extended_schema')
                          .merge(schemas)
      validation_options = {
        allPropertiesRequired: metadata.fetch(:openapi_all_properties_required,
                                              @config.openapi_all_properties_required),
        noAdditionalProperties: metadata.fetch(:openapi_no_additional_properties,
                                               @config.openapi_no_additional_properties)
      }
      begin
        errors = JSON::Validator.fully_validate(validation_schema, body, validation_options)
      rescue JSON::ParserError
        raise UnexpectedResponse, "Expected response body to be valid JSON\nResponse body: #{body}"
      end
      return unless errors.any?

      raise UnexpectedResponse,
            "Expected response body to match schema: #{errors.join("\n")}\n" \
            "Response body: #{format_body(body)}"
    end

    def format_body(body)
      JSON.pretty_generate(JSON.parse(body))
    rescue JSON::ParserError
      body
    end
  end

  class UnexpectedResponse < StandardError; end
end
