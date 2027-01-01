# frozen_string_literal: true

require 'test_helper'
require 'stringio'
require 'miniswag'
require 'minitest/miniswag_plugin'

class MinitestPluginTest < Minitest::Test
  def setup
    @previous_reporter = Minitest.reporter
    @previous_dry_run = ENV['MINISWAG_DRY_RUN']
    # Isolate from the caller's environment: the suite itself may run with
    # MINISWAG_DRY_RUN=1 set (a documented usage), which would otherwise
    # change what these tests observe.
    ENV.delete('MINISWAG_DRY_RUN')
  end

  def teardown
    Minitest.reporter = @previous_reporter
    if @previous_dry_run
      ENV['MINISWAG_DRY_RUN'] = @previous_dry_run
    else
      ENV.delete('MINISWAG_DRY_RUN')
    end
  end

  # Minitest 6 no longer auto-loads plugins from installed gems, so
  # miniswag registers the plugin itself. Repeated calls must not add
  # duplicates; Minitest 5's gem scan may append the name again on its own,
  # so the exact count is not the invariant (single reporter install is —
  # see the tests below).
  def test_register_plugin_is_idempotent
    Miniswag.register_minitest_plugin!
    before = Minitest.extensions.count('miniswag')
    Miniswag.register_minitest_plugin!
    Miniswag.register_minitest_plugin!

    assert_equal before, Minitest.extensions.count('miniswag')
  end

  def test_init_adds_a_single_reporter_even_when_called_twice
    Minitest.reporter = Minitest::CompositeReporter.new

    Minitest.plugin_miniswag_init(io: StringIO.new)
    Minitest.plugin_miniswag_init(io: StringIO.new)

    reporters = Minitest.reporter.reporters.grep(Miniswag::Reporter)
    assert_equal 1, reporters.size
  end

  def test_init_adds_reporter_when_suite_is_not_dry_run
    Minitest.reporter = Minitest::CompositeReporter.new

    Minitest.plugin_miniswag_init(io: StringIO.new)

    refute_empty Minitest.reporter.reporters.grep(Miniswag::Reporter)
  end

  def test_init_skips_generation_when_dry_run_env_set
    Minitest.reporter = Minitest::CompositeReporter.new
    ENV['MINISWAG_DRY_RUN'] = '1'

    Minitest.plugin_miniswag_init(io: StringIO.new)

    assert_empty Minitest.reporter.reporters.grep(Miniswag::Reporter)
  end
end