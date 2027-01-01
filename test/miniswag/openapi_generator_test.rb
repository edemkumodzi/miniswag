# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'json'
require 'yaml'

class OpenapiGeneratorTest < Minitest::Test
  def setup
    Miniswag.reset!
    @tmpdir = Dir.mktmpdir('miniswag_test')
    @config = Miniswag.config
    @config.openapi_root = @tmpdir
    @config.openapi_format = :json
    @config.openapi_specs = {
      'v1/openapi.json' => {
        openapi: '3.0.1',
        info: { title: 'Test API', version: 'v1' },
        paths: {}
      }
    }
  end

  def teardown
    FileUtils.rm_rf(@tmpdir) if @tmpdir
    Miniswag.reset!
  end

  def register_test_class_with_definitions(definitions)
    klass = Class.new
    klass.instance_variable_set(:@_miniswag_test_definitions, definitions)
    klass.define_singleton_method(:miniswag_test_definitions) do
      @_miniswag_test_definitions
    end
    Miniswag.register_test_class(klass)
  end

  # ── Basic generation ──────────────────────────────────────────────────

  def test_generates_json_file
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs', parameters: [] },
                                             response: { code: '200', description: 'Success' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    assert File.exist?(file_path), "Expected #{file_path} to exist"

    doc = JSON.parse(File.read(file_path))
    assert_equal '3.0.1', doc['openapi']
    assert doc['paths'].key?('/blogs')
    assert doc['paths']['/blogs']['get']['responses'].key?('200')
  end

  # ── YAML format ───────────────────────────────────────────────────────

  def test_generates_yaml_file
    @config.openapi_format = :yaml
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs', parameters: [] },
                                             response: { code: '200', description: 'Success' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    assert File.exist?(file_path)

    # Should be valid YAML but not valid JSON
    assert_raises(JSON::ParserError) { JSON.parse(File.read(file_path)) }
    doc = YAML.safe_load(File.read(file_path))
    assert_equal '3.0.1', doc['openapi']
  end

  # ── Multiple responses ────────────────────────────────────────────────

  def test_merges_multiple_responses
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs', parameters: [] },
                                             response: { code: '200', description: 'Success' },
                                             openapi_spec: nil
                                           },
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs', parameters: [] },
                                             response: { code: '401', description: 'Unauthorized' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    responses = doc['paths']['/blogs']['get']['responses']
    assert responses.key?('200')
    assert responses.key?('401')
  end

  # ── Produces → content conversion ─────────────────────────────────────

  def test_produces_converts_to_content
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs',
                                                          produces: ['application/json'], parameters: [] },
                                             response: { code: '200', description: 'Success',
                                                         schema: { type: :object, properties: { name: { type: :string } } } },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    response = doc['paths']['/blogs']['get']['responses']['200']

    # Schema should be moved under content/application/json
    assert response.key?('content')
    assert response['content'].key?('application/json')
    assert response['content']['application/json'].key?('schema')
    # Schema should be removed from response top level
    refute response.key?('schema')
  end

  # ── document: false is skipped ────────────────────────────────────────

  def test_skips_document_false
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: { verb: :get, summary: 'List blogs', parameters: [] },
                                             response: { code: '200', description: 'Success' },
                                             openapi_spec: nil,
                                             document: false
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    refute File.exist?(file_path)
  end

  # ── formData parameter → requestBody ──────────────────────────────────

  def test_form_fields_compose_with_configured_reference
    mime = 'multipart/form-data'
    ref = { '$ref' => '#/components/schemas/Base' }
    @config.openapi_specs = {
      'upload.json' => {
        openapi: '3.0.1', components: { schemas: { Base: { type: :object } } },
        paths: { '/upload' => { post: { requestBody: { content: { mime => { schema: ref } } } } } }
      }
    }
    params = [{ name: :title, in: :formData, type: :string, required: true },
              { name: :file, in: :formData, type: :file }]
    register_test_class_with_definitions([{
      path_item: { template: '/upload' }, operation: { verb: :post, consumes: [mime], parameters: params },
      response: { code: 201, description: 'Created' }
    }])
    Miniswag::OpenapiGenerator.new.generate!
    doc = JSON.parse(File.read(File.join(@tmpdir, 'upload.json')))
    schema = doc.dig('paths', '/upload', 'post', 'requestBody', 'content', mime, 'schema')
    assert_equal ['allOf'], schema.keys
    assert_equal [ref, { 'type' => 'object', 'required' => ['title'], 'properties' => {
      'title' => { 'type' => 'string' }, 'file' => { 'type' => 'string', 'format' => 'binary' }
    } }], schema['allOf']
  end

  def test_form_data_parameters_become_request_body
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :post,
                                               summary: 'Create blog',
                                               consumes: ['multipart/form-data'],
                                               parameters: [
                                                 { name: 'title', in: :formData, schema: { type: :string },
                                                   required: true },
                                                 { name: 'body', in: :formData, schema: { type: :string } }
                                               ]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    operation = doc['paths']['/blogs']['post']

    # formData params should be removed from parameters
    remaining_params = operation['parameters'] || []
    form_params = remaining_params.select { |p| p['in'] == 'formData' }
    assert_empty form_params

    # Should have requestBody instead
    assert operation.key?('requestBody')
    assert operation['requestBody']['content'].key?('multipart/form-data')
  end

  # ── body parameter → requestBody ──────────────────────────────────────

  def test_body_parameter_becomes_request_body
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :post,
                                               summary: 'Create blog',
                                               consumes: ['application/json'],
                                               parameters: [
                                                 { name: 'blog', in: :body, schema: { type: :object, properties: { title: { type: :string } } },
                                                   required: true }
                                               ]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    operation = doc['paths']['/blogs']['post']
    assert operation.key?('requestBody')
    assert operation['requestBody']['content'].key?('application/json')
  end

  # ── Targeted openapi_spec ─────────────────────────────────────────────

  def test_targeted_openapi_spec
    v1_path = File.join(@tmpdir, 'v1/openapi.json')
    FileUtils.mkdir_p(File.dirname(v1_path))
    File.write(v1_path, 'existing documentation')
    @config.openapi_specs['admin.json'] = {
      openapi: '3.0.1',
      info: { title: 'Admin API', version: 'v1' },
      paths: {}
    }

    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/admin/users' },
                                             operation: { verb: :get, summary: 'List users', parameters: [] },
                                             response: { code: '200', description: 'Success' },
                                             openapi_spec: 'admin.json'
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    # admin.json should have the path
    admin_path = File.join(@tmpdir, 'admin.json')
    admin_doc = JSON.parse(File.read(admin_path))
    assert admin_doc['paths'].key?('/admin/users')

    assert_equal 'existing documentation', File.read(v1_path)
  end

  def test_repeated_generation_merges_content_and_preserves_inputs
    @config.openapi_specs = {
      'pets.json' => {
        'openapi' => '3.0.1', 'produces' => ['application/json'], 'consumes' => ['application/json'],
        'paths' => { '/pets' => { 'get' => { 'responses' => {
          '200' => { 'content' => { 'application/json' => { 'example' => 'dog' } } }
        } } } }
      }
    }
    definitions = [{
      path_item: { template: '/pets', parameters: [{ name: :q, in: :query, type: :string, enum: %w[cat dog] }] },
      operation: { verb: :get }, response: { code: 200, description: 'ok', schema: { type: :string } }
    }]
    register_test_class_with_definitions(definitions)
    inputs = [@config.openapi_specs, definitions].deep_dup
    generator = Miniswag::OpenapiGenerator.new
    outputs = Array.new(2) do
      generator.generate!
      File.read(File.join(@tmpdir, 'pets.json'))
    end
    assert_equal inputs, [@config.openapi_specs, definitions]
    assert_equal outputs.first, outputs.last
    assert_equal 1, outputs.first.scan('"application/json"').size
    doc = JSON.parse(outputs.first)
    assert_empty doc.keys & %w[produces consumes]
    path = doc.fetch('paths').fetch('/pets')
    assert_equal %w[cat dog], path.dig('parameters', 0, 'schema', 'enum')
    media = path.dig('get', 'responses', '200', 'content', 'application/json')
    assert_equal 'dog', media['example']
    assert_equal 'string', media.dig('schema', 'type')
  end

  def test_invalid_second_spec_leaves_first_intact
    @config.openapi_specs = { 'one.json' => { openapi: '3.0' }, 'two.json' => { openapi: '3.0' } }
    path = File.join(@tmpdir, 'one.json')
    File.write(path, 'previous')
    register_test_class_with_definitions(%w[one.json two.json].map do |name|
      { openapi_spec: name, path_item: { template: '/pets' },
        operation: { verb: :post, consumes: name == 'one.json' ? ['application/json'] : [],
                     parameters: [{ name: :body, in: :body, schema: { type: :object } }] },
        response: { code: 200 } }
    end)
    assert_raises(Miniswag::ConfigurationError) { Miniswag::OpenapiGenerator.new.generate! }
    assert_equal 'previous', File.read(path)
  end

  def test_response_schema_without_produces
    register_test_class_with_definitions(
      { '/json' => nil, '/xml' => { 'application/xml' => { examples: { one: { value: '<a/>' } } } } }.map do |path, content|
        { path_item: { template: path }, operation: { verb: :get },
          response: { code: 200, description: 'ok', schema: { type: :string }, content: content }.compact }
      end
    )
    Miniswag::OpenapiGenerator.new.generate!
    paths = JSON.parse(File.read(File.join(@tmpdir, 'v1/openapi.json')))['paths']
    { '/json' => 'application/json', '/xml' => 'application/xml' }.each do |path, mime|
      content = paths.dig(path, 'get', 'responses', '200', 'content')
      assert_equal [mime], content.keys
      assert_equal({ 'type' => 'string' }, content.dig(mime, 'schema'))
    end
  end

  def test_response_schema_without_produces_uses_configured_media_types
    @config.openapi_specs = { 'v1/openapi.json' => { openapi: '3.0.1', paths: { '/pets' => { get: { responses: {
      '200' => { content: { 'application/xml' => { example: '<a/>' } } }
    } } } } } }
    register_test_class_with_definitions([{ path_item: { template: '/pets' }, operation: { verb: :get },
                                            response: { code: 200, description: 'ok', schema: { type: :string } } }])
    Miniswag::OpenapiGenerator.new.generate!
    doc = JSON.parse(File.read(File.join(@tmpdir, 'v1/openapi.json')))
    content = doc.dig('paths', '/pets', 'get', 'responses', '200', 'content')
    assert_equal({ 'application/xml' => { 'example' => '<a/>', 'schema' => { 'type' => 'string' } } }, content)
  end

  def test_shorthand_schema_fields_move_under_schema
    register_test_class_with_definitions([{
      path_item: { template: '/pets' }, response: { code: 200, description: 'ok' },
      operation: { verb: :get, parameters: [
        { name: :ids, in: :query, description: 'IDs', example: [1], type: :array, items: { type: :integer }, maxItems: 5 },
        { name: :page, in: :query, type: :integer, minimum: 1, default: 1 }
      ] }
    }])
    Miniswag::OpenapiGenerator.new.generate!
    doc = JSON.parse(File.read(File.join(@tmpdir, 'v1/openapi.json')))
    ids, page = doc.dig('paths', '/pets', 'get', 'parameters')
    assert_equal({ 'type' => 'array', 'items' => { 'type' => 'integer' }, 'maxItems' => 5 }, ids.delete('schema'))
    assert_equal({ 'name' => 'ids', 'in' => 'query', 'description' => 'IDs', 'example' => [1] }, ids)
    assert_equal({ 'type' => 'integer', 'default' => 1, 'minimum' => 1 }, page['schema'])
    assert_equal %w[in name schema], page.keys.sort
  end

  # ── Enum parameters ────────────────────────────────────────────────────

  def test_enum_parameters_converted
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :get, summary: 'List', parameters: [
                                                 { name: 'status', in: :query, schema: { type: :string }, enum: %w[draft published] }
                                               ]
                                             },
                                             response: { code: '200', description: 'OK' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    param = doc['paths']['/blogs']['get']['parameters'].first
    assert_equal %w[draft published], param['schema']['enum']
    refute param.key?('enum')
  end

  # ── Enum hash generates description ────────────────────────────────────

  def test_enum_hash_generates_description
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :get, summary: 'List', parameters: [
                                                 { name: 'status', in: :query, schema: { type: :string },
                                                   description: 'Filter by status',
                                                   enum: { draft: 'Not published', published: 'Live' } }
                                               ]
                                             },
                                             response: { code: '200', description: 'OK' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    param = doc['paths']['/blogs']['get']['parameters'].first
    assert_equal %w[draft published], param['schema']['enum']
    assert_match(/draft/, param['description'])
    assert_match(/published/, param['description'])
  end

  # ── File upload → binary schema ────────────────────────────────────────

  def test_file_upload_converted_to_binary
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/uploads' },
                                             operation: {
                                               verb: :post, summary: 'Upload',
                                               consumes: ['multipart/form-data'],
                                               parameters: [{ name: 'file', in: :formData, schema: { type: :file } }]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    operation = doc['paths']['/uploads']['post']
    file_schema = operation['requestBody']['content']['multipart/form-data']['schema']['properties']['file']
    assert_equal 'string', file_schema['type']
    assert_equal 'binary', file_schema['format']
  end

  # ── Request examples ───────────────────────────────────────────────────

  def test_request_examples_in_request_body
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :post, summary: 'Create',
                                               consumes: ['application/json'],
                                               parameters: [{ name: 'blog', in: :body, schema: { type: :object }, required: true }],
                                               request_examples: [
                                                 { value: { title: 'Hello' }, summary: 'Basic blog', name: 'basic' }
                                               ]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    operation = doc['paths']['/blogs']['post']
    examples = operation['requestBody']['content']['application/json']['examples']
    assert examples.key?('basic')
    assert_equal({ 'title' => 'Hello' }, examples['basic']['value'])
  end

  # ── Consumes/produces removed from operation ───────────────────────────

  def test_consumes_produces_removed_from_output
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :get, summary: 'List',
                                               consumes: ['application/json'],
                                               produces: ['application/json'],
                                               parameters: []
                                             },
                                             response: { code: '200', description: 'OK' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    operation = doc['paths']['/blogs']['get']
    refute operation.key?('consumes')
    refute operation.key?('produces')
  end

  # ── formData with encoding ─────────────────────────────────────────────

  def test_form_data_with_encoding
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/uploads' },
                                             operation: {
                                               verb: :post, summary: 'Upload',
                                               consumes: ['multipart/form-data'],
                                               parameters: [
                                                 { name: 'file', in: :formData, schema: { type: :file },
                                                   encoding: { contentType: ['image/png', 'image/jpeg'] } }
                                               ]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    content = doc['paths']['/uploads']['post']['requestBody']['content']['multipart/form-data']
    assert content.key?('encoding')
    assert_equal 'image/png,image/jpeg', content['encoding']['file']['contentType']
  end

  # ── formData required sets requestBody required ────────────────────────

  def test_form_data_required_sets_request_body_required
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs' },
                                             operation: {
                                               verb: :post, summary: 'Create',
                                               consumes: ['multipart/form-data'],
                                               parameters: [
                                                 { name: 'title', in: :formData, schema: { type: :string }, required: true }
                                               ]
                                             },
                                             response: { code: '201', description: 'Created' },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    request_body = doc['paths']['/blogs']['post']['requestBody']
    assert_equal true, request_body['required']
  end

  # ── Type upgrade (type → schema.type) ──────────────────────────────────

  def test_type_upgrade_to_schema
    register_test_class_with_definitions([
                                           {
                                             path_item: { template: '/blogs', parameters: [{ type: :string }] },
                                             operation: { verb: :get, summary: 'List',
                                                          parameters: [{ type: :string }] },
                                             response: { code: '200', description: 'OK',
                                                         headers: { 'X-Custom' => { type: :string } } },
                                             openapi_spec: nil
                                           }
                                         ])

    generator = Miniswag::OpenapiGenerator.new
    generator.generate!

    file_path = File.join(@tmpdir, 'v1/openapi.json')
    doc = JSON.parse(File.read(file_path))
    # Operation-level params should have schema instead of type
    op_param = doc['paths']['/blogs']['get']['parameters'].first
    assert op_param.key?('schema')
    refute op_param.key?('type')
    # Path-level params
    path_param = doc['paths']['/blogs']['parameters'].first
    assert path_param.key?('schema')
    # Response headers
    header = doc['paths']['/blogs']['get']['responses']['200']['headers']['X-Custom']
    assert header.key?('schema')
  end
end
