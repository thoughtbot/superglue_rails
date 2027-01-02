require "minitest/autorun"
require "capybara"
require "capybara/minitest"
require "selenium-webdriver"
require "git"
require "dotenv/load"
require "mini_racer"
require "humid"

ROOT_DIR = File.expand_path("../../../", __FILE__)
TMP_DIR = File.join(ROOT_DIR, "tmp")
SUPERGLUE_RAILS_PATH = ROOT_DIR
SUPERGLUE_SUPERGLUE_PATH = File.expand_path("../superglue", ROOT_DIR)
VERSION = File.read(File.expand_path("../../VERSION", __dir__)).strip

SERVER_PORT = "3000"

USE_TYPESCRIPT = ENV["USE_TYPESCRIPT"] == "1"
# none (--no-validator), auto (the generator's default), deepkit or typia
VALIDATOR = ENV.fetch("VALIDATOR", "none")
USE_SVGR = ENV["USE_SVGR"] == "1"
# turbo (--turbo, the generator's default) or standalone (--no-turbo)
NAVIGATOR = ENV.fetch("NAVIGATOR", "turbo")
USE_TURBO = NAVIGATOR == "turbo"

Minitest.load_plugins

class << Minitest
  remove_method :plugin_rails_init if method_defined?(:plugin_rails_init)
end

class SuperglueInstallationTest < Minitest::Test
  include Capybara::DSL
  include Capybara::Minitest::Assertions

  def teardown
    Capybara.reset_sessions!
    Capybara.use_default_driver
  end

  def setup
    ENV["BUNDLE_GEMFILE"] = nil

    Capybara.javascript_driver = :selenium_chrome_headless
    Capybara.current_driver = Capybara.javascript_driver
    Capybara.app_host = "http://localhost:#{SERVER_PORT}"
    Capybara.server_host = "localhost"
    Capybara.server_port = SERVER_PORT
  end

  def successfully(command, silent = false)
    silencer = if silent
      "1>/dev/null"
    else
      ""
    end

    return_value = system("#{command} #{silencer}")

    assert return_value
  end

  def update_package_json
    superglue_dir = ENV["SUPERGLUE_DIR"] || SUPERGLUE_SUPERGLUE_PATH

    js_version = JSON.parse(
      File.read(File.expand_path("package.json", superglue_dir)).strip
    )["version"]

    content = File.read("package.json").gsub(
      /"@thoughtbot\/superglue.*$/,
      "\"@thoughtbot/superglue\":\"file:#{superglue_dir}/thoughtbot-superglue-#{js_version}.tgz\","
    )

    File.open("package.json", "w") { |file| file.puts content }
  end

  def build_superglue_package
    superglue_dir = ENV["SUPERGLUE_DIR"] || SUPERGLUE_SUPERGLUE_PATH

    if !ENV["SUPERGLUE_DIR"] && !File.exist?(File.join(superglue_dir, "package.json"))
      Dir.chdir(ROOT_DIR) do
        successfully "git submodule update --init"
      end
    end

    Dir.chdir(superglue_dir) do
      successfully "npm install"
      successfully "npm run build"
      successfully "npm pack"
    end

    tgz = Dir.glob("#{superglue_dir}/thoughtbot-superglue-*.tgz").max_by { |f| File.mtime(f) }
    raise "No .tgz found in #{superglue_dir}" unless tgz

    tgz
  end

  def install_superglue(bundler: "esbuild")
    build_superglue_package

    successfully "echo \"gem 'superglue', path: '#{SUPERGLUE_RAILS_PATH}'\" >> Gemfile"
    successfully "echo \"gem 'humid'\" >> Gemfile"
    successfully "bundle install"

    FileUtils.rm_f("app/javascript/application.js")

    successfully "bundle exec rails generate superglue:install #{install_flags(bundler)}"
    update_package_json
    successfully "rm -rf node_modules"
    successfully "yarn cache clean"
    successfully "rm -f yarn.lock"
    successfully "yarn install --ignore-engines"
  end

  def install_flags(bundler)
    validator_flag = case VALIDATOR
    when "none" then "--no-validator"
    when "auto" then nil
    else "--validator=#{VALIDATOR}"
    end
    svgr_flag = USE_SVGR ? "--svgr" : "--no-svgr"
    typescript_flag = USE_TYPESCRIPT ? "--typescript" : "--no-typescript"
    turbo_flag = USE_TURBO ? "--turbo" : "--no-turbo"

    ["--bundler=#{bundler}", validator_flag, svgr_flag, typescript_flag, turbo_flag].compact.join(" ")
  end

  def generate_test_app(app_name, bundler: "esbuild")
    successfully "rails new #{app_name} \
       --javascript=#{bundler} \
       --skip-git \
       --skip-hotwire \
       --skip-spring \
       --no-rc \
       --skip_bootsnap"
  end

  def generate_scaffold
    successfully "bundle exec rails generate superglue:scaffold post body:string --force #{"--typescript" if USE_TYPESCRIPT}"
  end

  def reset_db
    successfully "RAILS_ENV=development bundle exec rake db:drop"
    successfully "RAILS_ENV=development bundle exec rake db:create"
    successfully "RAILS_ENV=development bundle exec rake db:migrate"
  end

  def compile_assets
    successfully "RAILS_ENV=development bundle exec rails assets:precompile"
  end

  def server_up
    pid = spawn "RAILS_ENV=development RAILS_SERVE_STATIC_FILES=t SECRET_KEY_BASE=FOOBAR bundle exec rails server -p #{SERVER_PORT}"
    sleep 5

    pid
  end

  def test_installation
    pid = nil
    Dir.mkdir(TMP_DIR) unless Dir.exist?(TMP_DIR)
    Dir.chdir(TMP_DIR) do
      FileUtils.rm_rf("testapp")
      generate_test_app "testapp"
      Dir.chdir("testapp") do
        successfully "bundle install"
        successfully "yarn add react react-dom @babel/preset-react"

        FileUtils.rm_f("public/index.html")
        install_superglue
        generate_scaffold
        reset_db
        compile_assets
        pid = server_up
      end
    end

    visit("/posts")
    assert page.has_content?("Body")
    assert page.has_content?("New Post")
    find("a", text: "New Post").click
    assert page.has_content?("Back")

    fill_in "post_body", with: "foobar"
    click_button "Create Post"
    successfully "ls #{TMP_DIR}/testapp/log/"
    sleep 30
    assert page.has_content?("Post was successfully created.")
    find("a", text: "Edit").click

    fill_in "post_body", with: "foobar"
    click_button "Update Post"
    assert page.has_content?("Post was successfully updated.")

    find("a", text: "Back").click
    assert page.has_content?("foobar")

    click_button "Delete"
    assert page.has_content?("Post was successfully destroyed.")
  ensure
    if pid
      Process.kill "TERM", pid
      Process.wait pid
    end
  end

  # Verify the SSR bundle builds and loads in MiniRacer.
  # If Humid.prepare succeeds, the full pipeline works:
  # glob imports resolved, shim globals (TextEncoder, URL) are
  # functional, and polyfills cover source-map-support's Node built-ins.
  def assert_ssr_bundle_loads(app_dir)
    bundle_path = File.join(app_dir, "app/assets/builds/server_rendering.js")
    map_path = File.join(app_dir, "app/assets/builds/server_rendering.js.map")
    shim_path = File.join(app_dir, "shim.js")

    assert File.exist?(bundle_path), "SSR bundle was not created"
    assert File.exist?(shim_path), "shim.js was not copied"

    ctx = MiniRacer::Context.new(timeout: 10_000)
    Humid.prepare(ctx,
      prepend: shim_path,
      application_path: bundle_path,
      source_map_path: (File.exist?(map_path) ? map_path : nil)
    )
  ensure
    ctx&.dispose
  end

  # Not named *_test.rb so this repo's own `rake test` doesn't load it.
  CONTENT_VALIDATION_TEST = File.join(__dir__, "fixtures", "content_validation_integration.rb")

  # Copy an integration test into the generated app and run it there. It
  # renders the scaffold's show page server side for a valid post and for one
  # that breaks its type; see fixtures/content_validation_integration.rb.
  def assert_content_validation
    validator_enabled = USE_TYPESCRIPT && VALIDATOR != "none"
    FileUtils.mkdir_p("test/integration")
    FileUtils.cp(CONTENT_VALIDATION_TEST, "test/integration/content_validation_test.rb")

    # `rails test` loads db/schema.rb into the test database, and migrating
    # the scaffold's migration is what writes it.
    successfully "RAILS_ENV=development bundle exec rails db:migrate"
    successfully "EXPECT_VALIDATION=#{validator_enabled ? 1 : 0} bundle exec rails test test/integration/content_validation_test.rb"
  end

  def assert_generated_files(bundler)
    ext = USE_TYPESCRIPT ? "tsx" : "jsx"

    # Scaffold produced .html.tsx/.html.jsx files
    assert File.exist?("app/views/posts/index.html.#{ext}"), "Scaffold should create index.html.#{ext}"
    assert File.exist?("app/views/posts/show.html.#{ext}"), "Scaffold should create show.html.#{ext}"
    assert File.exist?("app/views/posts/edit.html.#{ext}"), "Scaffold should create edit.html.#{ext}"
    assert File.exist?("app/views/posts/new.html.#{ext}"), "Scaffold should create new.html.#{ext}"
    assert File.exist?("app/views/posts/index.json.props"), "Scaffold should create index.json.props"

    # SSR files generated
    assert File.exist?("app/javascript/server_rendering.#{ext}"), "Should create server_rendering.#{ext}"
    assert File.exist?("config/initializers/humid.rb"), "Should create humid initializer"

    # ssr_context injected into ApplicationController
    app_controller = File.read("app/controllers/application_controller.rb")
    assert_includes app_controller, "ssr_context", "ApplicationController should have ssr_context"

    # Puma config has SSR setup
    puma_config = File.read("config/puma.rb")
    assert_includes puma_config, "on_worker_boot", "Puma config should have on_worker_boot"
    assert_includes puma_config, "MINI_RACER_SSR", "Puma config should reference MINI_RACER_SSR"

    # Controller should not have use_jsx_rendering_defaults
    refute_includes app_controller, "use_jsx_rendering_defaults", "Should not inject use_jsx_rendering_defaults"

    app_entry = File.read("app/javascript/application.#{ext}")
    server_entry = File.read("app/javascript/server_rendering.#{ext}")
    layout = File.read("app/views/layouts/application.html.erb")

    if USE_TURBO
      # The Turbo navigator mounts (or hydrates) the tree passed to start, and
      # renders pages from the page script in the layout.
      assert_includes app_entry, "@thoughtbot/superglue/turbo", "Application entry should use the Turbo navigator"
      assert_includes app_entry, "start(", "Application entry should pass its tree to start"
      assert_includes server_entry, "@thoughtbot/superglue/turbo", "Server renderer should use the Turbo navigator"
      assert_includes layout, "superglue_page_script", "Layout should write the page script"
    else
      # Application entry has hydration auto-detect
      assert_includes app_entry, "firstElementChild", "Application entry should have hydration auto-detect"
      assert_includes app_entry, "hydrateRoot", "Application entry should import hydrateRoot"
      refute_includes layout, "superglue_page_script", "Layout should not write the page script"
    end
  end

  def setup_ssr_test_app(app_name, bundler:)
    Dir.mkdir(TMP_DIR) unless Dir.exist?(TMP_DIR)
    Dir.chdir(TMP_DIR) do
      FileUtils.rm_rf(app_name)
      generate_test_app(app_name, bundler: bundler)
      Dir.chdir(app_name) do
        successfully "bundle install"
        successfully "yarn add react react-dom @babel/preset-react"

        FileUtils.rm_f("public/index.html")
        install_superglue(bundler: bundler)
        generate_scaffold

        assert_generated_files(bundler)

        successfully "yarn run build"

        app_dir = File.join(TMP_DIR, app_name)
        assert_ssr_bundle_loads(app_dir)
        assert_content_validation
      end
    end
  end

  def test_ssr_with_esbuild
    setup_ssr_test_app("testapp_ssr_esbuild", bundler: "esbuild")
  end

  def test_ssr_with_bun
    setup_ssr_test_app("testapp_ssr_bun", bundler: "bun")
  end

  def test_ssr_with_rollup
    setup_ssr_test_app("testapp_ssr_rollup", bundler: "rollup")
  end

  def test_ssr_with_webpack
    setup_ssr_test_app("testapp_ssr_webpack", bundler: "webpack")
  end
end
