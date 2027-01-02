require "test_helper"
require "rails/generators/test_case"
require "generators/superglue/install/install_generator"

class InstallGeneratorTest < Rails::Generators::TestCase
  tests Superglue::Generators::InstallGenerator
  destination File.expand_path("../../tmp/generators/install", __dir__)
  setup :prepare_destination

  test "defaults to TypeScript, typia and SVGR without TypeScript installed" do
    write_package_json

    choices = resolve_choices

    assert_equal "esbuild", choices[:bundler]
    assert choices[:use_typescript]
    assert_equal "typia", choices[:validator]
    assert choices[:use_svgr]
    assert_equal "typescript@^7", choices[:typescript_package]
  end

  test "defaults to deepkit on TypeScript 5" do
    write_package_json
    install_typescript("5.9.3")

    choices = resolve_choices

    assert_equal "deepkit", choices[:validator]
    assert_nil choices[:typescript_package]
  end

  test "defaults to deepkit on TypeScript 6" do
    write_package_json
    install_typescript("6.0.3")

    assert_equal "deepkit", resolve_choices[:validator]
  end

  test "defaults to typia on TypeScript 7" do
    write_package_json
    install_typescript("7.0.2")

    choices = resolve_choices

    assert_equal "typia", choices[:validator]
    assert_nil choices[:typescript_package]
  end

  test "reads the declared range when TypeScript is not installed" do
    write_package_json(typescript: "^5.4.2")

    choices = resolve_choices

    assert_equal "deepkit", choices[:validator]
    assert_nil choices[:typescript_package]
  end

  test "prefers the installed version over the declared range" do
    write_package_json(typescript: "^5.4.2")
    install_typescript("7.0.2")

    assert_equal "typia", resolve_choices[:validator]
  end

  test "treats a range without a version as undetected" do
    write_package_json(typescript: "latest")

    choices = resolve_choices

    assert_equal "typia", choices[:validator]
    assert_equal "typescript@^7", choices[:typescript_package]
  end

  test "installs TypeScript 6 for deepkit without TypeScript installed" do
    write_package_json

    choices = resolve_choices("--validator=deepkit")

    assert_equal "deepkit", choices[:validator]
    assert_equal "typescript@^6", choices[:typescript_package]
  end

  test "raises for typia on TypeScript 5" do
    write_package_json
    install_typescript("5.9.3")

    error = assert_raises(Thor::Error) { resolve_choices("--validator=typia") }

    assert_equal "typia requires TypeScript 7 or later, found TypeScript 5", error.message
  end

  test "raises for deepkit on TypeScript 7" do
    write_package_json
    install_typescript("7.0.2")

    error = assert_raises(Thor::Error) { resolve_choices("--validator=deepkit") }

    assert_equal "deepkit requires TypeScript 6 or earlier, found TypeScript 7", error.message
  end

  test "raises for an unknown validator" do
    write_package_json

    error = assert_raises(Thor::Error) { resolve_choices("--validator=zod") }

    assert_match "Unknown validator 'zod'", error.message
  end

  test "disables the validator with --no-validator" do
    write_package_json
    install_typescript("7.0.2")

    choices = resolve_choices("--no-validator")

    assert choices[:use_typescript]
    assert_equal "none", choices[:validator]
  end

  test "disables the validator with --skip-validator" do
    write_package_json

    assert_equal "none", resolve_choices("--skip-validator")[:validator]
  end

  test "still disables the validator with --validator=none" do
    write_package_json

    assert_equal "none", resolve_choices("--validator=none")[:validator]
  end

  test "allows --no-validator for JavaScript" do
    write_package_json

    choices = resolve_choices("--no-typescript", "--no-validator")

    refute choices[:use_typescript]
    assert_equal "none", choices[:validator]
  end

  test "uses no validator for JavaScript" do
    write_package_json

    choices = resolve_choices("--no-typescript")

    refute choices[:use_typescript]
    assert_equal "none", choices[:validator]
  end

  test "raises for a validator without TypeScript" do
    write_package_json

    error = assert_raises(Thor::Error) { resolve_choices("--no-typescript", "--validator=typia") }

    assert_match "requires TypeScript", error.message
  end

  test "disables SVGR with --no-svgr" do
    write_package_json

    refute resolve_choices("--no-svgr")[:use_svgr]
  end

  test "uses the requested bundler" do
    write_package_json

    assert_equal "webpack", resolve_choices("--bundler=webpack")[:bundler]
  end

  test "raises when no bundler is detected" do
    error = assert_raises(Thor::Error) do
      capture(:stdout) { resolve_choices }
    end

    assert_match "No bundler found", error.message
  end

  test "pins validator packages to superglue's peer ranges" do
    write_package_json
    install_superglue("ttsc" => ">=0.30.0 <0.31.0", "typia" => "^15.0.0")

    shell_arguments = Shellwords.split(peer_packages("typia", "ttsc", "@ttsc/unplugin").join(" "))

    assert_equal ["typia@^15.0.0", "ttsc@>=0.30.0 <0.31.0", "@ttsc/unplugin"], shell_arguments
  end

  test "installs validator packages unpinned without superglue installed" do
    write_package_json

    assert_equal ["typia", "ttsc"], peer_packages("typia", "ttsc")
  end

  test "wraps the layout's yield in the app root only once" do
    write_layout

    2.times { capture(:stdout) { generator.send(:update_application_layout) } }

    layout = File.read(File.join(destination_root, "app/views/layouts/application.html.erb"))
    assert_equal 1, layout.scan('<div id="app"><%= yield %></div>').size
    assert_equal 1, layout.scan('<div id="app">').size
    assert_equal 1, layout.scan("SUPERGLUE_INITIAL_PAGE_STATE").size
  end

  test "copies the Turbo navigator's entry, visit and layout with --turbo" do
    write_package_json
    turbo_generator = generator([], ["--turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        turbo_generator.send(:resolve_choices)
        turbo_generator.send(:copy_ts_files)
      end
    end

    assert_file "app/javascript/application.tsx", %r{from "@thoughtbot/superglue/turbo"}
    assert_file "app/javascript/application.tsx", /^import "@hotwired\/turbo";$/
    assert_file "app/javascript/application.tsx", /buildVisitAndRemote,/
    assert_file "app/javascript/application_visit.ts", /export const buildVisitAndRemote: BuildVisitAndRemote/
    assert_file "app/javascript/application.tsx", /start\(\(\) => \(/
    assert_file "app/javascript/application.tsx", /<Layout onClick=\{ujs\.onClick\} onSubmit=\{ujs\.onSubmit\}>/
    assert_file "app/javascript/components/Layout.tsx", /<div onClick=\{onClick\} onSubmit=\{onSubmit\}>/
    assert_no_file "app/javascript/application_remote.ts"
  end

  test "copies the JavaScript Turbo navigator files with --turbo --no-typescript" do
    write_package_json
    turbo_generator = generator([], ["--turbo", "--no-typescript"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        turbo_generator.send(:resolve_choices)
        turbo_generator.send(:copy_js_files)
      end
    end

    assert_file "app/javascript/application.jsx", %r{from "@thoughtbot/superglue/turbo"}
    assert_file "app/javascript/application.jsx", /buildVisitAndRemote,/
    assert_file "app/javascript/application_visit.js", /export const buildVisitAndRemote/
    assert_file "app/javascript/application.jsx", /<Layout onClick=\{ujs\.onClick\} onSubmit=\{ujs\.onSubmit\}>/
    assert_file "app/javascript/components/Layout.jsx", /<div onClick=\{onClick\} onSubmit=\{onSubmit\}>/
    assert_no_file "app/javascript/application_remote.js"
  end

  test "keeps the standalone navigator's files with --no-turbo" do
    write_package_json
    standalone_generator = generator([], ["--no-turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        standalone_generator.send(:resolve_choices)
        standalone_generator.send(:copy_ts_files)
      end
    end

    assert_file "app/javascript/application.tsx", %r{from "@thoughtbot/superglue";}
    assert_file "app/javascript/application_visit.ts"
    assert_file "app/javascript/components/Layout.tsx" do |layout|
      refute_includes layout, "ujs"
    end
  end

  test "copies a props layout digging only for JSON, with --turbo" do
    write_package_json
    turbo_generator = generator([], ["--turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        turbo_generator.send(:resolve_choices)
        turbo_generator.send(:copy_props_layout)
      end
    end

    assert_file "app/views/layouts/application.json.props" do |props_layout|
      refute_includes props_layout, "json.title"
      refute_includes props_layout, "X-Turbo-Request-Id"
      assert_includes props_layout, "path = request.format.json? ? param_to_dig_path(params[:props_at]) : nil"
    end
  end

  test "copies a server renderer with the Turbo navigator's layout with --turbo" do
    write_package_json
    turbo_generator = generator([], ["--turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        turbo_generator.send(:resolve_choices)
        turbo_generator.send(:copy_server_rendering)
      end
    end

    assert_file "app/javascript/server_rendering.tsx", %r{import \{ createApp \} from "@thoughtbot/superglue/turbo"}
    assert_file "app/javascript/server_rendering.tsx", /<Layout onClick=\{ujs\.onClick\} onSubmit=\{ujs\.onSubmit\}>/
  end

  test "installs Turbo with --turbo" do
    write_package_json
    turbo_generator = generator([], ["--turbo"])

    Dir.chdir(destination_root) { turbo_generator.send(:resolve_choices) }

    assert_includes turbo_generator.send(:runtime_packages), "@hotwired/turbo"
  end

  test "uses the Turbo navigator by default" do
    write_package_json
    default_generator = generator([], [])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        default_generator.send(:resolve_choices)
        default_generator.send(:copy_ts_files)
      end
    end

    assert_includes default_generator.send(:runtime_packages), "@hotwired/turbo"
    assert_file "app/javascript/application.tsx", %r{from "@thoughtbot/superglue/turbo"}
  end

  test "doesn't install Turbo with --no-turbo" do
    write_package_json
    standalone_generator = generator([], ["--no-turbo"])

    Dir.chdir(destination_root) { standalone_generator.send(:resolve_choices) }

    refute_includes standalone_generator.send(:runtime_packages), "@hotwired/turbo"
  end

  test "makes the layout a Turbo envelope with --turbo, only once" do
    write_layout(title: true)
    write_package_json
    turbo_generator = generator([], ["--turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        turbo_generator.send(:resolve_choices)
      end
      2.times { turbo_generator.send(:update_application_layout) }
    end

    layout = File.read(File.join(destination_root, "app/views/layouts/application.html.erb"))
    assert_equal 1, layout.scan("<%= superglue_page_script %>").size
    assert_equal 1, layout.scan('<div id="app"><%= yield %></div>').size
    assert_equal 2, layout.scan("<%= yield %>").size
    assert_equal 1, layout.scan('<meta name="turbo-cache-control" content="no-preview">').size
    assert_includes layout, "<title><%= content_for(:title) || \"App\" %></title>"
    refute_includes layout, "SUPERGLUE_INITIAL_PAGE_STATE"
  end

  test "treats a data-sg-replace without a value as set" do
    write_package_json
    standalone_generator = generator([], ["--no-turbo"])

    capture(:stdout) do
      Dir.chdir(destination_root) do
        standalone_generator.send(:resolve_choices)
        standalone_generator.send(:copy_ts_files)
      end
    end

    assert_file "app/javascript/application_visit.ts", /dataset\?\.sgReplace !== undefined/
  end

  private

  def write_layout(title: false)
    layout_dir = File.join(destination_root, "app", "views", "layouts")
    title_tag = title ? %(<title><%= content_for(:title) || "App" %></title>) : ""
    FileUtils.mkdir_p(layout_dir)
    File.write(File.join(layout_dir, "application.html.erb"), <<~ERB)
      <html>
        <head>
          #{title_tag}
          <%= javascript_include_tag "application", "data-turbo-track": "reload", type: "module" %>
        </head>
        <body>
          <%= yield %>
        </body>
      </html>
    ERB
  end

  def peer_packages(*package_names)
    Dir.chdir(destination_root) do
      generator.send(:superglue_peer_packages, *package_names)
    end
  end

  def install_superglue(peer_dependencies)
    superglue_dir = File.join(destination_root, "node_modules", "@thoughtbot", "superglue")
    FileUtils.mkdir_p(superglue_dir)
    File.write(
      File.join(superglue_dir, "package.json"),
      JSON.generate({"name" => "@thoughtbot/superglue", "peerDependencies" => peer_dependencies})
    )
  end

  def resolve_choices(*flags)
    install_generator = generator([], flags)

    Dir.chdir(destination_root) do
      install_generator.send(:resolve_choices)

      {
        bundler: install_generator.instance_variable_get(:@bundler),
        use_typescript: install_generator.instance_variable_get(:@use_typescript),
        validator: install_generator.instance_variable_get(:@validator),
        use_svgr: install_generator.instance_variable_get(:@use_svgr),
        typescript_package: install_generator.send(:typescript_package)
      }
    end
  end

  # An esbuild app from jsbundling-rails, optionally declaring a typescript range.
  def write_package_json(typescript: nil)
    dev_dependencies = {"esbuild" => "^0.25.0"}
    dev_dependencies["typescript"] = typescript if typescript

    File.write(
      File.join(destination_root, "package.json"),
      JSON.generate({"name" => "app", "devDependencies" => dev_dependencies})
    )
  end

  def install_typescript(version)
    typescript_dir = File.join(destination_root, "node_modules", "typescript")
    FileUtils.mkdir_p(typescript_dir)
    File.write(File.join(typescript_dir, "package.json"), JSON.generate({"name" => "typescript", "version" => version}))
  end
end
