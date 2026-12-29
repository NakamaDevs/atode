# Tests of fastlane/lib/atode_apple.rb (GH157-AC3 to AC5). Plain Ruby and
# minitest: no fastlane, no network, no credential.
require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "atode_apple"

class AtodeAppleTest < Minitest::Test
  SECRET = "test-password-not-real".freeze

  def setup
    @root = Dir.mktmpdir
    { "mobile" => "0.9.1", "desktop" => "0.13.1" }.each do |app, version|
      FileUtils.mkdir_p(File.join(@root, "apps", app))
      File.write(File.join(@root, "apps", app, "pubspec.yaml"), "name: x\nversion: #{version}\n")
    end
    @key = write("AuthKey.p8")
    @p12 = write("developer-id.p12")
    @app = File.join(@root, "Atode.app")
    FileUtils.mkdir_p(@app)
    @env = {
      "ASC_KEY_PATH" => @key, "ASC_KEY_ID" => "KEYID12345", "ASC_ISSUER_ID" => "issuer-not-real",
      "GITHUB_RUN_NUMBER" => "98", "GITHUB_RUN_ATTEMPT" => "1",
      "ATODE_DEVELOPER_ID_P12" => @p12, "ATODE_DEVELOPER_ID_P12_PASSWORD" => SECRET,
      "ATODE_MACOS_DMG" => write("built.dmg")
    }
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def write(name)
    path = File.join(@root, name)
    File.write(path, "not a credential\n")
    path
  end

  def refusal(lane, changes)
    error = assert_raises(AtodeApple::ConfigError) { AtodeApple.public_send(lane, @env.merge(changes), @root) }
    @env.values_at("ASC_KEY_ID", "ASC_ISSUER_ID", "ATODE_DEVELOPER_ID_P12_PASSWORD").each do |value|
      refute_includes error.message, value
    end
    error.message
  end

  def test_gh157_ac3_ios_names_every_missing_setting_and_no_value
    names = %w[ASC_KEY_PATH ASC_KEY_ID ASC_ISSUER_ID GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT]
    message = refusal(:ios_config, names.to_h { |name| [name, nil] })
    names.each { |name| assert_includes message, name }
    message = refusal(:ios_config, "ASC_KEY_PATH" => "/nowhere/key.p8")
    assert_equal "ASC_KEY_PATH names no file.", message
  end

  def test_gh157_ac3_ios_exports_for_internal_testing_and_pilot_uploads
    config = AtodeApple.ios_config(@env, @root)
    assert_equal "0.9.1", config[:version]
    options = AtodeApple.ios_build_options(@root, "/work", config[:api_key])
    export = options[:export_options]
    assert_equal true, export[:testFlightInternalTestingOnly]
    assert_equal "export", export[:destination]
    assert_equal "SZP43QR59Q", export[:teamID]
    # GH21-AC19: fastlane gives xcargs to the archive and to the export, and
    # export_xcargs only to the export. The archive must not get the key.
    refute options.key?(:xcargs)
    assert_equal true, options[:skip_build_archive], "the export must use the archive that the script signed"
    assert_includes options[:export_xcargs], "-allowProvisioningUpdates"
    assert_includes options[:export_xcargs], "-authenticationKeyID KEYID12345"
    archive = AtodeApple.ios_archive_options(@root, "/work")
    assert_equal true, archive[:skip_codesigning]
    assert_equal true, archive[:skip_package_ipa]
    assert_equal options[:archive_path], archive[:archive_path]
    %i[xcargs export_xcargs].each { |name| refute archive.key?(name) }
    refute options[:skip_package_ipa]
    assert options[:buildlog_path].start_with?("/work"), "the build log must go away with the work folder"
    store = AtodeApple.ios_build_options(@root, "/work", config[:api_key], internal_only: false)
    assert_equal false, store[:export_options][:testFlightInternalTestingOnly]
    upload = AtodeApple.testflight_options("/work/Atode.ipa")
    assert_equal false, upload[:distribute_external]
    assert_equal true, upload[:skip_submission]
  end

  def test_gh159_ac2_the_app_store_lane_submits_and_releases_nothing
    options = AtodeApple.app_store_options("/work/Atode.ipa", "1.0.0")
    %i[submit_for_review automatic_release].each { |name| assert_equal false, options[name] }
    %i[skip_metadata skip_screenshots].each { |name| assert_equal true, options[name] }
  end

  def test_gh157_ac5_mac_names_every_missing_setting_and_no_value
    names = %w[ASC_KEY_PATH ASC_KEY_ID ASC_ISSUER_ID ATODE_DEVELOPER_ID_P12 ATODE_DEVELOPER_ID_P12_PASSWORD]
    message = refusal(:mac_config, names.to_h { |name| [name, ""] })
    names.each { |name| assert_includes message, name }
    assert_includes refusal(:mac_config, "ATODE_MACOS_DMG" => "/nowhere/Atode.dmg"), "desktop:package:macos"
    assert_equal "0.13.1", AtodeApple.mac_config(@env, @root)[:version]
    assert_includes refusal(:mac_config, "ATODE_MACOS_DMG" => nil), "desktop:package:macos"
  end

  def test_gh157_ac5_the_inner_code_is_signed_before_the_app
    inside = %w[
      Contents/Frameworks/App.framework/Versions/A
      Contents/Frameworks/Outer.framework/Versions/A/Frameworks/Inner.framework
      Contents/Resources/data.bundle/Contents/Resources
      Contents/Resources/bin
    ]
    inside.each { |path| FileUtils.mkdir_p(File.join(@app, path)) }
    File.symlink("A", File.join(@app, "Contents/Frameworks/Outer.framework/Versions/Current"))
    File.write(File.join(@app, "Contents/Frameworks/libx.dylib"), "")
    order = AtodeApple.sign_order(@app).map { |path| path.delete_prefix("#{@app}/") }
    assert_equal [
      "Contents/Frameworks/Outer.framework/Versions/A/Frameworks/Inner.framework",
      "Contents/Frameworks/App.framework",
      "Contents/Frameworks/Outer.framework",
      "Contents/Frameworks/libx.dylib",
      "Contents/Resources/bin/atode",
      @app
    ], order
  end

  def test_gh157_ac5_codesign_uses_the_hardened_runtime_and_a_timestamp
    command = AtodeApple.codesign("/a", identity: "Developer ID Application", keychain: "/k", entitlements: "/e")
    assert_equal ["codesign", "--force", "--options", "runtime", "--timestamp", "--keychain", "/k",
                  "--entitlements", "/e", "--sign", "Developer ID Application", "/a"], command
    assert_includes AtodeApple.codesign("/a", identity: "-"), "--timestamp=none"
    refute_includes command, "--deep"
  end

  def test_gh157_ac5_the_app_and_the_cli_have_their_own_entitlements
    cli = File.join(@app, "Contents/Resources/bin/atode")
    assert_equal "/r/fastlane/atode-cli.entitlements", AtodeApple.entitlements(cli, @app, "/r")
    assert_equal "/r/apps/desktop/macos/Runner/Release.entitlements", AtodeApple.entitlements(@app, @app, "/r")
    assert_nil AtodeApple.entitlements(File.join(@app, "Contents/Frameworks/App.framework"), @app, "/r")
  end
end
