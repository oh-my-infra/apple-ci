require "minitest/autorun"

def opt_out_usage; end
def desc(*); end
def lane(*); end

load File.expand_path("../fastlane/Fastfile", __dir__)

class AppleCiSentryXcconfigTest < Minitest::Test
  def test_preserves_double_slashes_in_sentry_dsn
    dsn = "https://public@example.invalid/42"

    assert_equal("https:/$()/public@example.invalid/42", apple_ci_escape_xcconfig_value(dsn))
  end

  def test_writes_a_runner_private_xcconfig
    Dir.mktmpdir do |directory|
      original_runner_temp = ENV["RUNNER_TEMP"]
      original_dsn = ENV["SENTRY_DSN"]
      ENV["RUNNER_TEMP"] = directory
      ENV["SENTRY_DSN"] = "https://public@example.invalid/42"

      xcconfig = apple_ci_prepare_sentry_xcconfig

      assert_equal(
        "SENTRY_DSN = https:/$()/public@example.invalid/42\n",
        File.read(xcconfig.path)
      )
    ensure
      xcconfig&.close!
      ENV["RUNNER_TEMP"] = original_runner_temp
      ENV["SENTRY_DSN"] = original_dsn
    end
  end
end
