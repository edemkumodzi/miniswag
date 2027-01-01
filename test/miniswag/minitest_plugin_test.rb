# frozen_string_literal: true

require 'test_helper'
require 'stringio'
require 'miniswag'
require 'minitest/miniswag_plugin'

class MinitestPluginTest < Minitest::Test
  def teardown
    Minitest.reporter = @previous_reporter if defined?(@previous_reporter)
  end

  # Minitest 6 no longer auto-loads plugins from installed gems, so
  # miniswag registers the plugin itself. Registration must be idempotent
  # because Minitest 5 may also auto-load it.
  def test_registers_plugin_exactly_once
    Miniswag.register_minitest_plugin!
    Miniswag.register_minitest_plugin!

    assert_equal 1, Minitest.extensions.count('miniswag')
  end

  def test_init_adds_a_single_reporter_even_when_called_twice
    @previous_reporter = Minitest.reporter
    Minitest.reporter = Minitest::CompositeReporter.new

    Minitest.plugin_miniswag_init(io: StringIO.new)
    Minitest.plugin_miniswag_init(io: StringIO.new)

    reporters = Minitest.reporter.reporters.grep(Miniswag::Reporter)
    assert_equal 1, reporters.size
  end

  def test_init_adds_reporter_when_suite_is_not_dry_run
    @previous_reporter = Minitest.reporter
    Minitest.reporter = Minitest::CompositeReporter.new
    ENV.delete('MINISWAG_DRY_RUN')

    Minitest.plugin_miniswag_init(io: StringIO.new)

    refute_empty Minitest.reporter.reporters.grep(Miniswag::Reporter)
  end

  def test_init_skips_generation_when_dry_run_env_set
    @previous_reporter = Minitest.reporter
    Minitest.reporter = Minitest::CompositeReporter.new
    ENV['MINISWAG_DRY_RUN'] = '1'

    Minitest.plugin_miniswag_init(io: StringIO.new)

    assert_empty Minitest.reporter.reporters.grep(Miniswag::Reporter)
  ensure
    ENV.delete('MINISWAG_DRY_RUN')
  end
end