# Tests of fastlane/lib/atode_play.rb (GH67-AC3, AC4). Plain Ruby and
# minitest: no Fastlane, no network, no credential.
#   ruby -Ifastlane/lib fastlane/test/atode_play_test.rb
require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "atode_play"

class AtodePlayTest < Minitest::Test
  SECRET = "test-password-not-real"

  def setup
    @root = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@root, "apps/mobile"))
    File.write(File.join(@root, "apps/mobile/pubspec.yaml"), "name: atode_mobile\nversion: 0.7.4\n")
    @key = File.join(@root, "play-service-account.json")
    File.write(@key, "{}\n")
    @keystore = File.join(@root, "upload.p12")
    File.write(@keystore, "not a keystore\n")
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def env(extra = {})
    {
      "ATODE_PLAY_JSON_KEY_FILE" => @key,
      "ATODE_ANDROID_KEYSTORE" => @keystore,
      "ATODE_ANDROID_KEYSTORE_PASSWORD" => SECRET,
    }.merge(extra).reject { |_, v| v.nil? }
  end

  def refusal(extra)
    error = assert_raises(AtodePlay::ConfigError) { AtodePlay.config(env(extra), @root) }
    refute_includes error.message, SECRET
    refute_includes error.message, @key if extra.key?("ATODE_PLAY_JSON_KEY_FILE") && extra["ATODE_PLAY_JSON_KEY_FILE"].nil?
    error.message
  end

  def test_gh67_ac3_a_full_setup_gives_the_bundle_and_the_draft_state
    config = AtodePlay.config(env, @root)
    assert_equal File.join(@root, "build/mobile/atode-mobile-0.7.4.aab"), config[:aab]
    assert_equal @key, config[:json_key]
    assert_equal "draft", config[:release_status]
    assert_equal "0.7.4", config[:version]
  end

  def test_gh67_ac3_each_missing_variable_is_named
    {
      "ATODE_PLAY_JSON_KEY_FILE" => nil,
      "ATODE_ANDROID_KEYSTORE" => nil,
      "ATODE_ANDROID_KEYSTORE_PASSWORD" => nil,
    }.each_key do |name|
      message = refusal(name => nil)
      assert_includes message, name
    end
    message = refusal("ATODE_PLAY_JSON_KEY_FILE" => "", "ATODE_ANDROID_KEYSTORE_PASSWORD" => "")
    assert_includes message, "ATODE_PLAY_JSON_KEY_FILE"
    assert_includes message, "ATODE_ANDROID_KEYSTORE_PASSWORD"
  end

  def test_gh67_ac3_a_missing_file_is_refused_without_its_path
    message = refusal("ATODE_PLAY_JSON_KEY_FILE" => File.join(@root, "nope.json"))
    assert_includes message, "ATODE_PLAY_JSON_KEY_FILE names no file"
    refute_includes message, "nope.json"
    message = refusal("ATODE_ANDROID_KEYSTORE" => File.join(@root, "nope.p12"))
    assert_includes message, "ATODE_ANDROID_KEYSTORE names no file"
  end

  def test_gh67_ac3_the_release_status_is_draft_or_completed
    assert_equal "completed", AtodePlay.config(env("ATODE_PLAY_RELEASE_STATUS" => "completed"), @root)[:release_status]
    assert_equal "draft", AtodePlay.config(env("ATODE_PLAY_RELEASE_STATUS" => ""), @root)[:release_status]
    %w[inProgress halted live].each do |status|
      assert_includes refusal("ATODE_PLAY_RELEASE_STATUS" => status), "ATODE_PLAY_RELEASE_STATUS must be draft or completed"
    end
  end

  def test_gh67_ac3_a_build_number_must_be_a_whole_number
    assert_includes refusal("ATODE_ANDROID_BUILD_NUMBER" => "98a"), "ATODE_ANDROID_BUILD_NUMBER"
    AtodePlay.config(env("ATODE_ANDROID_BUILD_NUMBER" => "9801"), @root)
  end

  def test_gh159_ac2_the_production_lane_makes_only_a_draft
    config = AtodePlay.promote_config(env("ATODE_ANDROID_BUILD_NUMBER" => "9801"))
    options = AtodePlay.promote_options(config)
    assert_equal ["internal", "production", "draft", 9801],
                 options.values_at(:track, :track_promote_to, :track_promote_release_status, :version_code)
    assert_equal true, options[:skip_upload_aab]
    refute options.key?(:rollout)
    error = assert_raises(AtodePlay::ConfigError) { AtodePlay.promote_config({}) }
    assert_includes error.message, "ATODE_PLAY_JSON_KEY_FILE"
    assert_includes error.message, "ATODE_ANDROID_BUILD_NUMBER"
  end

  def test_gh67_ac4_the_upload_goes_to_the_internal_track_only
    options = AtodePlay.upload_options(AtodePlay.config(env, @root))
    assert_equal "com.nakamadevs.atode", options[:package_name]
    assert_equal "internal", options[:track]
    assert_equal File.join(@root, "build/mobile/atode-mobile-0.7.4.aab"), options[:aab]
    assert_equal @key, options[:json_key]
    assert_equal "draft", options[:release_status]
    %i[skip_upload_apk skip_upload_metadata skip_upload_changelogs skip_upload_images skip_upload_screenshots].each do |name|
      assert_equal true, options[name], name
    end
    assert_equal false, options[:validate_only]
    assert_equal true, AtodePlay.upload_options(AtodePlay.config(env, @root), validate_only: true)[:validate_only]
    refute options.values.include?(SECRET)
  end
end
