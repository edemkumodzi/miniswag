# frozen_string_literal: true

require 'active_support/core_ext/object/to_query'
require 'json'
require 'uri'

module Miniswag
  class RequestFactory
    RACK_HEADERS = {
      'Accept' => 'HTTP_ACCEPT', 'Content-Type' => 'CONTENT_TYPE',
      'Authorization' => 'HTTP_AUTHORIZATION', 'Host' => 'HTTP_HOST'
    }.freeze
    SEPARATORS = { form: ',', spaceDelimited: '%20', pipeDelimited: '|' }.freeze

    attr_accessor :metadata, :params, :headers

    def initialize(metadata, params = {}, headers = {}, config = Miniswag.config)
      @config = config
      @metadata = metadata
      @params = params.transform_keys(&:to_s)
      @headers = headers.transform_keys(&:to_s)
    end

    def build_request
      spec = @config.get_openapi_spec(metadata[:openapi_spec])
      operation = metadata.fetch(:operation)
      groups = parameters(operation, spec).group_by { |p| p[:in].to_s }
      request = {
        verb: operation.fetch(:verb),
        path: build_path(spec, groups),
        headers: build_headers(operation, spec, groups.fetch('header', []))
      }
      content_type = request[:headers]['CONTENT_TYPE']
      request[:payload] = build_payload(content_type, groups) if content_type
      request
    end

    private

    def parameters(operation, spec)
      declared = Array(operation[:parameters]) + Array(metadata.dig(:path_item, :parameters))
      declared.map! do |param|
        ref = param['$ref'] || param[:$ref]
        next param unless ref

        key = ref.delete_prefix('#/components/parameters/').to_sym
        spec.dig(:components, :parameters, key) || raise(ArgumentError, "Referenced parameter '#{ref}' must be defined")
      end
      declared.concat(security_parameters(operation[:security] || spec[:security] || [], spec))
      declared.uniq { |p| [p[:in].to_s, p[:name].to_s] }
    end

    def security_parameters(requirements, spec)
      schemes = spec.dig(:components, :securitySchemes) || {}
      # Never required: tests for 401 responses deliberately omit credentials.
      requirements.flat_map(&:keys).filter_map do |name|
        scheme = schemes[name.to_sym]
        next unless scheme

        scheme[:type].to_s == 'apiKey' ? scheme.slice(:name, :in) : { name: 'Authorization', in: :header }
      end
    end

    def server_path(spec)
      server = spec.dig(:servers, 0)
      return '' unless server

      url = server.fetch(:url).gsub(/\{([^}]+)\}/) { server.dig(:variables, Regexp.last_match(1).to_sym, :default) }
      URI.parse(url).path.delete_suffix('/')
    end

    def build_path(spec, groups)
      path = server_path(spec) + metadata.dig(:path_item, :template)
      groups.fetch('path', []).each do |param|
        name = param[:name].to_s
        value = params.fetch(name) { raise ArgumentError, "`#{name}` parameter key present in path but not provided in params" }
        path.gsub!("{#{name}}", URI.encode_www_form_component(value.to_s).gsub('+', '%20'))
      end
      query = groups.fetch('query', []).filter_map do |param|
        name = param[:name].to_s
        next query_part(param, name, params[name]) if params.key?(name)

        # Error responses may be testing the omission itself.
        raise MissingParameterError, name if param[:required] && success_expected?
      end
      query.empty? ? path : "#{path}?#{query.join('&')}"
    end

    def success_expected?
      metadata.dig(:response, :code).to_s.start_with?('2')
    end

    def query_part(param, name, value)
      style = param[:style]&.to_sym || :form
      explode = param.fetch(:explode, style == :form)
      case (param.dig(:schema, :type) || param[:type])&.to_sym
      when :object
        return { name => value }.to_query if style == :deepObject
        raise ArgumentError, "Unsupported object query style #{style}" unless style == :form
        return value.to_query if explode

        separator = ','
      when :array
        separator = SEPARATORS.fetch(style) { raise ArgumentError, "Unsupported array query style #{style}" }
        return URI.encode_www_form(name => value) if explode
      else
        return URI.encode_www_form(name => value.to_s)
      end
      items = value.to_a.flatten.map { |item| URI.encode_www_form_component(item.to_s) }
      "#{URI.encode_www_form_component(name)}=#{items.join(separator)}"
    end

    def build_headers(operation, spec, declared)
      result = {}
      declared.each do |param|
        name = param[:name].to_s
        value = params.fetch(name) { headers[name] }
        if value.nil?
          raise ArgumentError, "Missing required header #{name}" if param[:required]

          next
        end
        result[RACK_HEADERS.fetch(name, name)] = value.to_s
      end
      produces = operation[:produces] || spec[:produces]
      consumes = operation[:consumes] || spec[:consumes]
      host = operation[:host] || spec[:host]
      result['HTTP_ACCEPT'] = headers.fetch('Accept', produces.first) if produces
      result['CONTENT_TYPE'] = headers.fetch('Content-Type', consumes.first) if consumes
      result['HTTP_HOST'] = host if host
      result
    end

    def build_payload(content_type, groups)
      media = content_type.partition(';').first.strip.downcase
      if %w[application/x-www-form-urlencoded multipart/form-data].include?(media)
        return groups.fetch('formData', []).each_with_object({}) do |param, form|
          name = param[:name]
          next if param[:required] == false && !params.key?(name.to_s)

          form[name] = params.fetch(name.to_s) { raise MissingParameterError, name }
        end
      end

      body = groups.dig('body', 0)
      return unless body

      value = params.fetch(body[:name].to_s) do
        return if body[:required] == false

        raise MissingParameterError, body[:name]
      end
      media == 'application/json' || media.end_with?('+json') ? value.to_json : value
    end
  end

  class MissingParameterError < StandardError
    attr_reader :body_param

    def initialize(body_param)
      @body_param = body_param
      super("Missing parameter '#{body_param}'. Provide it in a `params` block.")
    end
  end
end
