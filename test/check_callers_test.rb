require "minitest/autorun"
require "tmpdir"
require_relative "../scripts/check_callers"

class CheckCallersTest < Minitest::Test
  TAG = "v260101.1"
  SHA = "a" * 40

  def test_requires_verified_annotated_tag_targeting_a_commit
    ref = { "type" => "tag", "sha" => "b" * 40 }
    info = { "tag" => TAG, "sha" => ref["sha"], "object" => { "type" => "commit", "sha" => SHA },
             "verification" => { "verified" => true, "reason" => "valid" } }
    api = { "ref/tags/#{TAG}" => { "object" => ref }, "tags/#{ref['sha']}" => info }.method(:fetch)
    assert_equal SHA, CheckCallers.resolve(TAG, api: api)
    legacy = "v2026.01.01.1"
    legacy_api = { "ref/tags/#{legacy}" => { "object" => ref },
                   "tags/#{ref['sha']}" => info.merge("tag" => legacy) }.method(:fetch)
    assert_equal SHA, CheckCallers.resolve(legacy, api: legacy_api)
    info["verification"]["verified"] = false
    assert_raises(RuntimeError) { CheckCallers.resolve(TAG, api: api) }
    ref["type"] = "commit"
    assert_raises(RuntimeError) { CheckCallers.resolve(TAG, api: api) }
  end

  def test_rejects_invalid_tags_before_contacting_github
    %w[260101.1 v260101.01 v260101.0 v260229.1 v261301.1 v2026.02.29.1 v260101.1-beta.2].each do |tag|
      assert_raises(RuntimeError) { CheckCallers.resolve(tag, api: ->(_) { flunk "unexpected API call" }) }
    end
  end

  def test_checks_every_workflow_and_the_exact_bundle_without_running_app_code
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p("#{dir}/fastlane")
      FileUtils.mkdir_p("#{dir}/.github/workflows")
      %w[Gemfile Gemfile.lock].each { |f| FileUtils.cp(File.join(CheckCallers::ROOT, f), dir) }
      fastfile = "#{dir}/fastlane/Fastfile"
      File.write(fastfile, <<~APP)
        import_from_git(url: "https://github.com/oh-my-infra/apple-ci.git", path: "fastlane/Fastfile", branch: "#{TAG}")
        raise "never execute this file"
      APP
      check = -> { CheckCallers.check(dir, TAG, SHA) }
      assert_raises(RuntimeError, &check)
      workflow = "jobs:\n  ios:\n    uses: oh-my-infra/apple-ci/.github/workflows/ios-testflight.yml@#{SHA}\n"
      File.write("#{dir}/.github/workflows/app.yml", workflow)
      check.call
      assert_raises(RuntimeError) { CheckCallers.check(dir, "v2026.01.01.2", SHA) }
      other = "#{dir}/.github/workflows/other.yaml"
      File.write(other, workflow.sub(SHA, "main"))
      assert_raises(RuntimeError, &check)
      File.delete(other)
      File.write("#{dir}/Gemfile.lock", "drift")
      assert_raises(RuntimeError, &check)
    end
  end
end
