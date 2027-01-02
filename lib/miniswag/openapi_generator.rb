# frozen_string_literal: true

require 'active_support/core_ext/file/atomic'
require 'active_support/core_ext/hash/deep_merge'
require 'active_support/core_ext/hash/keys'
require 'json'
require 'yaml'

module Miniswag
  class OpenapiGenerator
    # Shorthand keys that OpenAPI 3 only allows inside a parameter's schema.
    SCHEMA_KEYS = %w[
      type format nullable items properties additionalProperties default pattern multipleOf
      minimum maximum exclusiveMinimum exclusiveMaximum minLength maxLength minItems maxItems uniqueItems
    ].freeze

    def initialize(config = Miniswag.config)
      @config = config
    end

    def generate!
      @config.validate!
      definitions = Miniswag.registered_test_classes.flat_map(&:miniswag_test_definitions)
      definitions.reject! { |d| !d[:response] || d[:document] == false || d[:response][:document] == false }
      default = @config.openapi_specs.keys.first
      groups = definitions.group_by { |d| d[:openapi_spec] || default }

      # Finish validation and serialization before replacing any existing spec.
      files = groups.to_h { |name, entries| [name, render(@config.get_openapi_spec(name), entries)] }
      files.each do |name, contents|
        path = File.join(@config.openapi_root, name)
        FileUtils.mkdir_p(File.dirname(path))
        File.atomic_write(path) { |file| file.write(contents) }
        puts "Miniswag: OpenAPI doc generated at #{path}"
      end
    end

    private

    def render(spec, definitions)
      raise ConfigurationError, 'Unsupported OpenAPI version' unless spec[:openapi].to_s.start_with?('3.')

      # String keys keep configured paths, status codes and media types identical
      # to their DSL counterparts. The deep conversion also isolates mutations.
      doc = spec.deep_stringify_keys
      produces = doc.delete('produces')
      consumes = doc.delete('consumes')
      doc.delete('schemes')
      doc['paths'] ||= {}
      definitions.each do |definition|
        entry = definition.deep_stringify_keys
        path = entry.fetch('path_item')
        template = path.delete('template')
        operation = entry.fetch('operation')
        verb = operation.delete('verb').to_s
        response = entry.fetch('response')
        code = response.delete('code').to_s
        response.delete('document')
        configured = doc['paths'].dig(template.to_s, verb, 'responses', code, 'content')
        normalize_response(response, operation.delete('produces') || produces, configured)
        operation['responses'] = { code => response }
        operation.delete('schemes')
        path[verb] = operation
        doc['paths'].deep_merge!(template.to_s => path)
      end
      doc['paths'].each_value { |path| normalize_path(path, consumes) }
      return YAML.dump(JSON.parse(JSON.generate(doc))) if @config.openapi_format == :yaml

      JSON.pretty_generate(doc)
    end

    def normalize_response(response, produces, configured_content)
      response['headers']&.each_value { |header| normalize_parameter(header) }
      schema = response.delete('schema')
      return unless schema

      content = response['content'] ||= {}
      media = Array(produces)
      media = content.keys | (configured_content || {}).keys if media.empty?
      media = ['application/json'] if media.empty?
      media.each { |mime| (content[mime.to_s] ||= {})['schema'] = schema }
    end

    def normalize_path(path, consumes)
      shared = extract_body(path)
      path.slice(*%w[get post put patch delete options head trace]).each_value do |operation|
        media = operation.delete('consumes') || consumes
        operation.delete('produces')
        examples = operation.delete('request_examples')
        params = (extract_body(operation) + shared).uniq { |p| [p['in'].to_s, p['name'].to_s] }
        next if params.empty?
        raise ConfigurationError, 'Request body needs a media type; declare consumes' if Array(media).empty?

        body = operation['requestBody'] ||= {}
        body['required'] = true if params.any? { |p| p['required'] }
        content = body['content'] ||= {}
        Array(media).each do |mime|
          target = content[mime.to_s] ||= {}
          add_body_schema(target, params)
          Array(examples).each do |example|
            target['examples'] ||= {}
            target['examples'][example['name'].to_s] = {
              'summary' => example['summary'] || operation['summary'], 'value' => example['value']
            }
          end
        end
      end
    end

    def extract_body(node)
      parameters = node['parameters']
      return [] unless parameters

      parameters.each { |param| normalize_parameter(param) }
      body, regular = parameters.partition { |param| %w[body formData].include?(param['in'].to_s) }
      node['parameters'] = regular
      body
    end

    def normalize_parameter(param)
      return if param.key?('$ref') || param.key?('content')

      schema = param['schema'] ||= {}
      param['required'] = schema.delete('required') if schema['required'] == true
      SCHEMA_KEYS.each { |key| schema[key] = param.delete(key) if param.key?(key) }
      schema.merge!('type' => 'string', 'format' => 'binary') if schema['type'].to_s == 'file'
      enum = param.delete('enum')
      if enum.is_a?(Hash)
        lines = enum.map { |key, text| "* `#{key}` #{text}" }
        param['description'] = [param['description'], *lines].compact.join("\n")
        enum = enum.keys
      end
      schema['enum'] = enum if enum
      param.delete('schema') if schema.empty?
    end

    def add_body_schema(target, params)
      form = nil
      params.each do |param|
        schema = param.fetch('schema', {})
        schema['description'] = param['description'] if param['description']
        if param['in'].to_s == 'body'
          target['schema'] ||= schema
          next
        end

        name = param.fetch('name').to_s
        form ||= form_schema(target)
        (form['properties'] ||= {})[name] = schema
        (form['required'] ||= []) << name if param['required']
        encoding = param['encoding']
        next unless encoding

        types = encoding['contentType']
        encoding['contentType'] = types.join(',') if types.is_a?(Array)
        (target['encoding'] ||= {})[name] = encoding
      end
    end

    def form_schema(target)
      schema = target['schema'] ||= { 'type' => 'object' }
      return schema unless schema.key?('$ref')

      # OpenAPI 3.0 ignores siblings of a Reference Object.
      fields = { 'type' => 'object' }
      target['schema'] = { 'allOf' => [schema, fields] }
      fields
    end
  end
end
