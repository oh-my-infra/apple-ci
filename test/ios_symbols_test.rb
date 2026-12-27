require "minitest/autorun"
require "yaml"

def opt_out_usage; end
def desc(*); end
def lane(*); end

load File.expand_path("../fastlane/Fastfile", __dir__)

class IosSymbolsTest < Minitest::Test
  UUID = "00112233-4455-6677-8899-aabbccddeeff"

  def setup
    @dir = Dir.mktmpdir
    @app = File.join(@dir, "Products/Applications/Example.app")
    @dwarf = File.join(@dir, "dSYMs/Example.app.dSYM/Contents/Resources/DWARF/Example")
    @ipa = File.join(@dir, "Example.ipa")
    @args = { archive: @dir, ipa: @ipa, temp: @dir, bundle_id: "org.example.app",
              version: "1.0", build: "14", commit: "a" * 40, dsn: "synthetic-value" }
    FileUtils.mkdir_p([@app, File.dirname(@dwarf)])
    File.write(@dwarf, "debug")
    File.write(@ipa, "export")
    @properties = { "CFBundleIdentifier" => "org.example.app", "CFBundleExecutable" => "Example",
                    "CFBundleShortVersionString" => "1.0", "CFBundleVersion" => "14",
                    "SENTRY_DSN" => "synthetic-value" }
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def stage(uuid: UUID, exported: UUID)
    commands = lambda do |tool, *args|
      case tool
      when "/usr/libexec/PlistBuddy" then @properties.fetch(args[1].split(":").last)
      when "unzip" then "payload"
      when "xcrun"
        path = args.last
        id = path == @dwarf ? uuid : (path.start_with?(@app) ? UUID : exported)
        "UUID: #{id.upcase} (arm64) fixture\n"
      else raise "Unexpected command"
      end
    end
    AppleCiSymbols.stub(:read!, commands) { AppleCiSymbols.stage!(**@args) }
  end

  def test_only_stages_main_symbols_and_metadata
    stage
    folder = File.join(@dir, "apple-ci-symbols")
    assert_equal %w[Example manifest.json], Dir.children(folder).sort
    manifest = JSON.parse(File.read(File.join(folder, "manifest.json")))
    refute_includes manifest.to_s, "synthetic-value"
    assert_equal [UUID], manifest["uuids"]
    assert_equal "14", manifest["build"]
    assert_equal Digest::SHA256.hexdigest("debug"), manifest["sha256"]
    args = @args.slice(:temp, :commit, :build)
    assert_equal @ipa, AppleCiSymbols.checked_ipa!(**args)
    assert_raises(RuntimeError) { AppleCiSymbols.checked_ipa!(**args.merge(build: "15")) }
    assert_raises(RuntimeError) { AppleCiSymbols.checked_ipa!(**args.merge(commit: "b" * 40)) }
    File.write(@ipa, "replacement")
    assert_raises(RuntimeError) { AppleCiSymbols.checked_ipa!(**args) }
  end

  def test_missing_or_unrelated_symbols_and_different_export_are_fatal
    assert_raises(RuntimeError) { stage(uuid: UUID.reverse) }
    assert_raises(RuntimeError) { stage(uuid: "malformed") }
    assert_raises(RuntimeError) { stage(exported: UUID.sub("00", "22")) }
    File.unlink(@dwarf)
    assert_raises(RuntimeError) { stage }
    refute File.exist?(File.join(@dir, "apple-ci-symbols"))
  end

  def test_wrong_bundle_version_or_build_stops_staging
    [:bundle_id, :version, :build, :dsn].each do |key|
      value = @args[key]
      @args[key] = "other"
      assert_raises(RuntimeError) { stage }
      @args[key] = value
    end
  end

  def test_opt_in_runs_hook_before_apple_upload_with_step_scoped_token
    workflow = YAML.load_file(File.expand_path("../.github/workflows/ios-testflight.yml", __dir__))
    trigger = workflow["on"] || workflow[true]
    assert_equal false, trigger.dig("workflow_call", "inputs", "sentry-dsyms", "default")
    job = workflow.dig("jobs", "testflight")
    assert_equal "${{ inputs.upload && !inputs.sentry-dsyms }}", job.dig("env", "APPLE_CI_UPLOAD")
    steps = job["steps"]
    uploads = steps.select { |step| step.dig("env", "SENTRY_AUTH_TOKEN") }
    assert_equal 1, uploads.length
    hook = uploads.first
    assert_includes hook.fetch("run"), "scripts/upload-sentry-dsyms.sh --prepared"
    publish = steps.find { |s| s["run"].to_s.include?("fastlane shared_ios_upload_verified") }
    assert_equal "inputs.sentry-dsyms && inputs.upload", hook["if"]
    assert_equal hook["if"], publish["if"]
    assert_operator steps.index(hook), :<, steps.index(publish)
    refute publish["continue-on-error"]
    refute hook["continue-on-error"]
  end

  def test_real_macho_and_export_without_apple_credentials
    skip "Requires Xcode" unless RUBY_PLATFORM.include?("darwin")

    binary = File.join(@app, "Example")
    source = File.join(@dir, "example.c")
    File.write(source, "int main(void) { return 0; }")
    AppleCiSymbols.read!("xcrun", "clang", "-g", source, "-o", binary)
    File.unlink(@dwarf)
    AppleCiSymbols.read!("xcrun", "dsymutil", "--flat", "-o", @dwarf, binary)
    File.write(File.join(@app, "Info.plist"), JSON.generate(@properties))
    AppleCiSymbols.read!("plutil", "-convert", "binary1", File.join(@app, "Info.plist"))
    FileUtils.mkdir_p(File.join(@dir, "Payload"))
    FileUtils.cp_r(@app, File.join(@dir, "Payload"))
    File.unlink(@ipa)
    Dir.chdir(@dir) { AppleCiSymbols.read!("zip", "-qr", @ipa, "Payload") }
    AppleCiSymbols.stage!(**@args)
    assert_equal AppleCiSymbols.uuids!(binary), AppleCiSymbols.uuids!(File.join(@dir, "apple-ci-symbols/Example"))
  end
end
