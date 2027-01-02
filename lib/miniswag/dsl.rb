# frozen_string_literal: true

require 'active_support/core_ext/object/deep_dup'

module Miniswag
  module DSL
    def miniswag_test_definitions
      @_miniswag_test_definitions ||= []
    end

    def openapi_spec(name)
      @_miniswag_openapi_spec_name = name
    end

    def metadata
      @_miniswag_context || {}
    end

    def path(template, &block)
      with_context(path_item: { template: template, parameters: [] }, &block)
    end

    %i[get post patch put delete head options trace].each do |verb|
      define_method(verb) do |summary, &block|
        with_context(operation: { verb: verb, summary: summary, parameters: [] }, &block)
      end
    end

    %i[operationId deprecated security description].each do |key|
      define_method(key) { |value| metadata.fetch(:operation)[key] = value }
    end

    %i[tags consumes produces schemes].each do |key|
      define_method(key) { |*values| metadata.fetch(:operation)[key] = values }
    end

    def parameter(attributes)
      attributes = attributes.merge(required: true) if attributes[:in].to_s == 'path'
      target = metadata[:operation] || metadata.fetch(:path_item)
      target[:parameters] << attributes
    end

    def request_body_example(value:, summary: nil, name: nil)
      examples = metadata.fetch(:operation)[:request_examples] ||= []
      examples << { value: value, summary: summary, name: name || examples.size }.compact
    end

    def response(code, description, **options, &block)
      response = { code: code, description: description }.merge(options)
      # Response-specific extensions must not change sibling operations.
      with_context(operation: metadata.fetch(:operation).deep_dup, response: response, before_blocks: [], &block)
    end

    def schema(value)
      unless value.nil? || value.is_a?(Hash)
        raise ArgumentError, "Response schema must be a Hash, got #{value.inspect}. Omit `schema` for responses without a body"
      end

      metadata.fetch(:response)[:schema] = value
    end

    def header(name, attributes)
      headers = metadata.fetch(:response)[:headers] ||= {}
      headers[name] = attributes
    end

    def examples(values = nil)
      values&.each_with_index { |(mime, value), i| example(mime, "example_#{i}", value) }
    end

    def example(mime, name, value, summary = nil, description = nil)
      content = metadata.fetch(:response)[:content] ||= {}
      media = content[mime] ||= {}
      media[:examples] ||= {}
      media[:examples][name.to_sym] = { value: value, summary: summary, description: description }.compact
    end

    def before(&block)
      metadata.fetch(:before_blocks) << block
    end

    def params(&block)
      metadata[:params_block] = block
    end

    def run_test!(description = nil, &assertions)
      name = miniswag_test_name(description)
      definition = metadata.slice(:path_item, :operation, :response).deep_dup
      definition[:openapi_spec] = @_miniswag_openapi_spec_name
      definition[:test_name] = name
      setup_blocks = metadata.fetch(:before_blocks).dup
      params_block = metadata[:params_block]
      miniswag_test_definitions << definition
      Miniswag.register_test_class(self)

      define_method(name) do
        setup_blocks.each { |block| instance_exec(&block) }
        values = instance_exec(&params_block) if params_block
        execute_miniswag_request(definition, values || {})
        instance_exec(response, &assertions) if assertions
      end
    end

    private

    def with_context(**attributes, &block)
      previous = @_miniswag_context
      @_miniswag_context = metadata.merge(attributes)
      instance_exec(&block) if block
    ensure
      @_miniswag_context = previous
    end

    def miniswag_test_name(description)
      code = metadata.fetch(:response).fetch(:code)
      description ||= "returns a #{code} response"
      name = ['test', metadata.dig(:operation, :verb), metadata.dig(:path_item, :template), code, description]
             .join('_').gsub(/[^a-zA-Z0-9]+/, '_').downcase
      return name unless method_defined?(name)

      raise ArgumentError, "Duplicate miniswag test '#{name}': give run_test! a unique description"
    end
  end
end
