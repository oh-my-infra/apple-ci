# frozen_string_literal: true

require "date"
require "fileutils"
require "json"
require "open3"
require "yaml"

# Read caller files as data. Never load a caller's Gemfile or Fastfile.
module CheckCallers
  ROOT = File.expand_path("..", __dir__)
  REPO = "oh-my-infra/apple-ci"
  module_function

  def github(path)
    data, status = Open3.capture2("gh", "api", "repos/#{REPO}/git/#{path}")
    raise "Cannot verify apple-ci tag" unless status.success?

    JSON.parse(data)
  end

  def resolve(tag, api: method(:github))
    match = /\Av(?:(\d{4})\.(\d{2})\.(\d{2})|(\d{2})(\d{2})(\d{2}))\.[1-9]\d*\z/.match(tag)
    raise "Expected a signed calendar tag (vYYMMDD.x or vYYYY.MM.DD.N)" unless match

    year, month, day = match[1] ? match.captures.first(3) : ["20#{match[4]}", match[5], match[6]]
    raise "Invalid calendar date" unless Date.valid_date?(year.to_i, month.to_i, day.to_i)

    ref = api.call("ref/tags/#{tag}").fetch("object")
    raise "Expected an annotated tag" unless ref["type"] == "tag"

    info = api.call("tags/#{ref.fetch('sha')}")
    target = info.fetch("object")
    unless info["tag"] == tag && info["sha"] == ref["sha"] && target["type"] == "commit" &&
           info.dig("verification", "verified") == true && info.dig("verification", "reason") == "valid" &&
           /\A[a-f0-9]{40}\z/.match?(target["sha"])
      raise "Unverified or mismatched apple-ci tag"
    end
    target.fetch("sha")
  end

  def check(dir, tag, sha)
    %w[Gemfile Gemfile.lock].each do |file|
      raise "#{dir}: #{file} differs from apple-ci" unless FileUtils.compare_file(File.join(ROOT, file), File.join(dir, file))
    end
    fastfile = File.read(File.join(dir, "fastlane/Fastfile"))
    imports = fastfile.scan(/^\s*import_from_git\(([^)]*)\)/m).flatten
    shared = imports.select { |args| args.include?(REPO) }
    expected = %r{\A\s*url:\s*"https://github.com/#{REPO}\.git",\s*path:\s*"fastlane/Fastfile",\s*branch:\s*"#{Regexp.escape(tag)}"\s*\z}
    raise "#{dir}: unexpected Fastfile import" unless shared.one? && expected.match?(shared.first)

    pins = Dir.glob(File.join(dir, ".github/workflows/*.{yml,yaml}")).flat_map do |path|
      jobs = YAML.safe_load_file(path).fetch("jobs")
      jobs.values.filter_map { |job| job["uses"] }.select { |name| name.start_with?("#{REPO}/") }
    end
    valid = %w[ios-testflight macos-developer-id].map { |name| "#{REPO}/.github/workflows/#{name}.yml@#{sha}" }
    raise "#{dir}: missing or mismatched workflow pin" if pins.empty? || !(pins - valid).empty?
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby scripts/check_callers.rb TAG APP_DIR ..." if ARGV.size < 2
  tag = ARGV.shift
  sha = CheckCallers.resolve(tag)
  ARGV.each do |dir|
    CheckCallers.check(dir, tag, sha)
    puts "#{dir} matches apple-ci bundle and #{tag} (#{sha})"
  end
end
