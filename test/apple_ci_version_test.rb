require "minitest/autorun"

def opt_out_usage; end
def desc(*); end
def lane(*); end

load File.expand_path("../fastlane/Fastfile", __dir__)

class AppleCiVersionTest < Minitest::Test
  def validate(marketing_version: "2026.08.29", tag: "v2026.08.29.1", tagger_date: "2026.08.29")
    AppleCiVersion.validate_calendar_release(
      marketing_version: marketing_version,
      tag: tag,
      tagger_date: tagger_date
    )
  end

  def test_accepts_matching_calendar_release
    assert_equal "2026.08.29.1", validate
  end

  def test_rejects_missing_revision
    assert_raises(ArgumentError) { validate(tag: "v2026.08.29") }
  end

  def test_rejects_zero_padded_revision
    assert_raises(ArgumentError) { validate(tag: "v2026.08.29.01") }
  end

  def test_rejects_invalid_date
    assert_raises(ArgumentError) do
      validate(marketing_version: "2026.02.30", tag: "v2026.02.30.1", tagger_date: "2026.02.30")
    end
  end

  def test_rejects_stale_marketing_version
    error = assert_raises(ArgumentError) do
      validate(marketing_version: "2026.08.16")
    end
    assert_match "does not match marketing version", error.message
  end

  def test_rejects_tag_created_on_another_date
    error = assert_raises(ArgumentError) do
      validate(tagger_date: "2026.08.30")
    end
    assert_match "does not match tagger date", error.message
  end

  def test_requires_annotated_tag
    assert_raises(ArgumentError) { validate(tagger_date: "") }
  end

  def compact(tag: "261229.1", version: "#{tag}.0", date: "2026.12.29")
    AppleCiVersion.validate_compact_release(marketing_version: version, tag: tag, tagger_date: date)
  end

  def test_compact_products_are_separate_from_shared_calendar_tags
    assert_equal "261229.1", compact
    assert_equal "280229.128", compact(tag: "280229.128", date: "2028.02.29")
    assert AppleCiVersion.supported_tag?("261229.1")
    assert AppleCiVersion.supported_tag?("v2026.12.29.1")
    assert AppleCiVersion.supported_tag?("v1.0.1")
    assert_raises(ArgumentError) { validate(marketing_version: "261229.1.0", tag: "261229.1") }
    assert_raises(ArgumentError) { compact(tag: "v2026.12.29.1") }
  end

  def test_rejects_malformed_compact_tags_and_stale_versions
    ["261229", "261229.0", "261229.01", "261229.1.0", "261229.1\n", "261229.1;echo", "1.2"].each do |tag|
      refute AppleCiVersion.supported_tag?(tag)
      assert_raises(ArgumentError) { compact(tag: tag) }
    end
    assert_raises(ArgumentError) { compact(tag: "260229.1", date: "2026.02.29") }
    assert_raises(ArgumentError) { compact(date: "") }
    assert_raises(ArgumentError) { compact(date: "2026.12.30") }
    %w[261229.1 261229.1.1 261229.2.0 261230.1.0].each do |version|
      assert_raises(ArgumentError) { compact(version: version) }
    end
  end

  def test_compact_tagger_uses_shanghai_midnight
    instant = Time.utc(2026, 12, 28, 16).to_i
    define_singleton_method(:sh) do |command, log:|
      assert_includes command, "%(taggerdate:unix)"
      refute log
      instant.to_s
    end
    assert_equal "261229.1", apple_ci_compact_release_version(marketing_version: "261229.1.0", tag: "261229.1")
  end
end

class AppleCiTagVerificationTest < Minitest::Test
  def valid_payload
    {
      "tag" => "v2026.08.30.1",
      "object" => { "type" => "commit" },
      "verification" => { "verified" => true, "reason" => "valid" }
    }
  end

  def test_accepts_valid_github_tag_signature
    assert AppleCiTagVerification.validate!(valid_payload, expected_tag: "v2026.08.30.1")
  end

  def test_compact_tags_still_require_a_verified_commit_tag
    payload = valid_payload.merge("tag" => "261229.1")
    assert AppleCiTagVerification.validate!(payload, expected_tag: "261229.1")
    assert_raises(ArgumentError) do
      AppleCiTagVerification.validate!(payload.merge("verification" => {}), expected_tag: "261229.1")
    end
  end

  def test_rejects_unsigned_tag
    payload = valid_payload.merge("verification" => { "verified" => false, "reason" => "unsigned" })
    error = assert_raises(ArgumentError) do
      AppleCiTagVerification.validate!(payload, expected_tag: "v2026.08.30.1")
    end
    assert_match "unsigned", error.message
  end

  def test_rejects_mismatched_tag
    assert_raises(ArgumentError) do
      AppleCiTagVerification.validate!(valid_payload, expected_tag: "v2026.08.30.2")
    end
  end

  def test_rejects_non_commit_target
    payload = valid_payload.merge("object" => { "type" => "tag" })
    assert_raises(ArgumentError) do
      AppleCiTagVerification.validate!(payload, expected_tag: "v2026.08.30.1")
    end
  end
end
