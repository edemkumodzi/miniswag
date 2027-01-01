# frozen_string_literal: true

require 'test_helper'

class ConfigurationTest < Minitest::Test
  def setup
    @config = Miniswag::Configuration.new
  end

  # ── Defaults ──────────────────────────────────────────────────────────

  def test_defaults
    assert_nil @config.openapi_root
    assert_equal({}, @config.openapi_specs)
    assert_equal :json, @config.openapi_format
    assert_equal false, @config.openapi_all_properties_required
    assert_equal false, @config.openapi_no_additional_properties
  end

  # ── openapi_root ──────────────────────────────────────────────────────

  def test_validate_raises_without_openapi_root
    @config.openapi_specs = { 'v1.json' => { openapi: '3.0' } }
    error = assert_raises(Miniswag::ConfigurationError) { @config.validate! }
    assert_match(/openapi_root/, error.message)
  end

  # ── openapi_specs ─────────────────────────────────────────────────────

  def test_validate_raises_without_openapi_specs
    @config.openapi_root = '/tmp'
    @config.openapi_specs = {}
    error = assert_raises(Miniswag::ConfigurationError) { @config.validate! }
    assert_match(/openapi_specs/, error.message)
  end

  def test_validate_raises_with_nil_openapi_specs
    @config.openapi_root = '/tmp'
    @config.openapi_specs = nil
    error = assert_raises(Miniswag::ConfigurationError) { @config.validate! }
    assert_match(/openapi_specs/, error.message)
  end

  # ── openapi_format ────────────────────────────────────────────────────

  def test_validate_raises_with_unknown_format
    @config.openapi_root = '/tmp'
    @config.openapi_specs = { 'v1.json' => { openapi: '3.0' } }
    @config.openapi_format = :xml
    error = assert_raises(Miniswag::ConfigurationError) { @config.validate! }
    assert_match(/openapi_format/, error.message)
  end

  def test_validate_accepts_json_format
    @config.openapi_root = '/tmp'
    @config.openapi_specs = { 'v1.json' => { openapi: '3.0' } }
    @config.openapi_format = :json
    @config.validate! # should not raise
  end

  def test_validate_accepts_yaml_format
    @config.openapi_root = '/tmp'
    @config.openapi_specs = { 'v1.yaml' => { openapi: '3.0' } }
    @config.openapi_format = :yaml
    @config.validate! # should not raise
  end

  # ── get_openapi_spec ──────────────────────────────────────────────────

  def test_get_openapi_spec_returns_first_when_name_nil
    spec = { openapi: '3.0' }
    @config.openapi_specs = { 'v1.json' => spec }
    assert_equal spec, @config.get_openapi_spec(nil)
  end

  def test_get_openapi_spec_returns_named_spec
    spec1 = { openapi: '3.0', info: { title: 'V1' } }
    spec2 = { openapi: '3.0', info: { title: 'V2' } }
    @config.openapi_specs = { 'v1.json' => spec1, 'v2.json' => spec2 }
    assert_equal spec2, @config.get_openapi_spec('v2.json')
  end

  def test_get_openapi_spec_raises_for_unknown_name
    @config.openapi_specs = { 'v1.json' => { openapi: '3.0' } }
    error = assert_raises(Miniswag::ConfigurationError) { @config.get_openapi_spec('v99.json') }
    assert_match(/Unknown openapi_spec/, error.message)
  end

  # ── Key normalization ─────────────────────────────────────────────────

  def test_string_keyed_specs_are_symbolized
    @config.openapi_specs = { 'v1.json' => { 'openapi' => '3.0.1', 'info' => { 'title' => 'T' } } }
    assert_equal({ openapi: '3.0.1', info: { title: 'T' } }, @config.get_openapi_spec('v1.json'))
    assert @config.openapi_specs.key?('v1.json'), 'filename keys must stay as given'
  end

  def test_get_openapi_spec_raises_when_no_specs_defined
    assert_raises(Miniswag::ConfigurationError) { @config.get_openapi_spec(nil) }
  end

  # ── Setters ───────────────────────────────────────────────────────────

  def test_all_properties_required_setter
    @config.openapi_all_properties_required = true
    assert_equal true, @config.openapi_all_properties_required
  end

  def test_no_additional_properties_setter
    @config.openapi_no_additional_properties = true
    assert_equal true, @config.openapi_no_additional_properties
  end
end
