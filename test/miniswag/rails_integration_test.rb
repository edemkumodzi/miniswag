# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'open3'

class RailsIntegrationTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)

  def test_generation_and_serving_in_a_rails_app
    Dir.mktmpdir do |root|
      @root = root
      %w[bin config/initializers test/integration openapi/v1].each { |dir| FileUtils.mkdir_p(File.join(root, dir)) }
      write 'bin/rails', <<~RUBY
        #!/usr/bin/env ruby
        APP_PATH = File.expand_path('../config/application', __dir__)
        require 'rails/commands'
      RUBY
      File.chmod(0o755, File.join(root, 'bin/rails'))
      write 'config/application.rb', <<~RUBY
        require 'rails'
        require 'action_controller/railtie'
        require 'rails/test_unit/railtie'
        require 'miniswag'
        require 'miniswag/api'
        require 'miniswag/ui'
        class SampleApp < Rails::Application
          config.root = Dir.pwd
          config.eager_load = false
          config.secret_key_base = 'test' * 20
          config.hosts.clear
        end
      RUBY
      write 'config/environment.rb', "require_relative 'application'\nRails.application.initialize!"
      write 'Rakefile', "require_relative 'config/application'\nRails.application.load_tasks"
      write 'config/routes.rb', <<~RUBY
        Rails.application.routes.draw do
          mount Miniswag::Ui::Engine => '/swagger'
          mount Miniswag::Ui::Engine => '/api-docs', as: :shared_ui
          mount Miniswag::Api::Engine => '/api-docs'
          mount Miniswag::Api::Engine => '/specs', as: :separate_api
          mount Miniswag::Api::Engine => '/absolute', as: :absolute_api
          get '/pets/:id', to: ->(env) { [200, { 'content-type' => 'application/json' }, ['{"id":7}']] }
          get '/v1/status', to: ->(env) { [200, {}, ['ok']] }
        end
      RUBY
      write 'test/test_helper.rb', "require_relative '../config/environment'\nrequire 'rails/test_help'"
      write 'test/openapi_helper.rb', File.read("#{ROOT}/lib/generators/miniswag/install/templates/openapi_helper.rb")
      %w[api ui].each do |gem|
        template = "#{ROOT}/miniswag-#{gem}/lib/generators/miniswag/#{gem}/install/templates/miniswag_#{gem}.rb"
        write "config/initializers/miniswag_#{gem}.rb", File.read(template)
      end
      write 'config/initializers/zz_auth.rb', <<~RUBY
        Miniswag::Ui.configure do |c|
          c.basic_auth_enabled = true
          c.basic_auth_credentials 'reader', 'private-password'
          c.openapi_endpoint '/specs/v1/openapi.json', 'Separate API'
          c.openapi_endpoint 'https://docs.example.com/absolute/v1/openapi.json', 'Absolute URL'
          c.openapi_endpoint 'http://remote.example/v1/openapi.json', 'Remote'
          c.openapi_endpoint 'http://www.example.com:8090/v1/openapi.json', 'Other port'
          c.openapi_endpoint 'http://www.example.com/local/openapi.json', 'Local'
          c.title = '<unsafe>'
          c.oauth_config_object[:appName] = "Sam's </script> app"
        end
      RUBY
      write 'test/integration/pets_test.rb', <<~'RUBY'
        require 'openapi_helper'
        class PetsTest < Miniswag::TestCase
          path '/pets/{id}' do
            parameter name: :id, in: :path, type: :integer
            get 'Fetch pet' do
              produces 'application/json'
              response 200, 'Success' do
                before { @id = 7 }
                params { { id: @id } }
                schema type: :object, properties: { id: { type: :integer } }
                run_test! { |response| assert_equal @id, JSON.parse(response.body)['id'] }
              end
            end
          end

          def test_docs
            auth = { 'Authorization' => ActionController::HttpAuthentication::Basic.encode_credentials('reader', 'private-password') }
            get '/swagger/index.html'
            assert_response :unauthorized
            get '/swagger/index.html', headers: auth
            assert_response :success
            refute_includes response.body, 'private-password'
            refute_includes response.body, '<unsafe>'
            refute_includes response.body, '</script> app'
            url = Miniswag::Ui.config.config_object[:urls].first[:url]
            get url
            assert_response :unauthorized
            get url, headers: auth
            assert_response :success
            get '/api-docs/index.html', headers: auth
            assert_response :success
            get '/specs/v1/openapi.json'
            assert_response :unauthorized
            get '/specs/v1/openapi.json', headers: auth
            assert_response :success
            %w[https://docs.example.com https://docs.example.com:12345 http://docs.example.com http://10.0.0.5].each do |origin|
              get "#{origin}/absolute/v1/openapi.json"
              assert_response :unauthorized
              get "#{origin}/absolute/v1/openapi.json", headers: auth
              assert_response :success
            end
            host! 'www.example.com'
            https! false
            get '/v1/status'
            assert_response :success
            get '/local/openapi.json'
            assert_response :unauthorized
            env = Rack::MockRequest.env_for('/specs/../openapi/v1/openapi.json')
            status, _, body = Rails.application.call(env)
            body.close if body.respond_to?(:close)
            assert_equal 401, status
          end
        end
      RUBY

      spec = File.join(root, 'openapi/v1/openapi.json')
      write 'openapi/v1/openapi.json', '{}'
      rails 'test', 'test/integration/pets_test.rb'
      assert_equal '{}', File.read(spec)
      rails 'miniswag:swaggerize'
      assert_equal 'Success', JSON.parse(File.read(spec)).dig('paths', '/pets/{id}', 'get', 'responses', '200', 'description')
      write 'openapi/v1/openapi.json', '{}'
      output, status = run_rails('miniswag:swaggerize', 'ADDITIONAL_OPTS=-n test_docs')
      refute status.success?, output
      assert_includes output, 'incomplete run'
      assert_equal '{}', File.read(spec)
    end
  end

  private

  def write(path, data)
    File.write(File.join(@root, path), data)
  end

  def rails(*args)
    output, status = run_rails(*args)
    assert status.success?, output
  end

  def run_rails(*args)
    libs = %w[lib miniswag-api/lib miniswag-ui/lib].map { |path| File.join(ROOT, path) }
    env = { 'RAILS_ENV' => 'test', 'RUBYLIB' => libs.join(File::PATH_SEPARATOR), 'MINISWAG_DRY_RUN' => nil }
    Open3.capture2e(env, 'bin/rails', *args, chdir: @root)
  end
end
