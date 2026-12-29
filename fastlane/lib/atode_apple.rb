# The settings of the iOS and macOS lanes (GH157-AC3 to AC5). Plain Ruby, so
# the tests run without fastlane. As in atode_play.rb, this code checks only
# that each credential is set and that each file exists. It never reads a
# credential file and never puts a value in a message.
require "shellwords"

module AtodeApple
  TEAM = "SZP43QR59Q".freeze
  IOS_PACKAGE = "com.nakamadevs.atode".freeze
  IOS_APP_STORE_ID = "6847145624".freeze
  MAC_IDENTITY = "Developer ID Application".freeze
  MAC_CLI = "Contents/Resources/bin/atode".freeze

  class ConfigError < StandardError; end

  def self.version(root, app)
    File.read(File.join(root, app, "pubspec.yaml"))[/^version:\s*(\d+\.\d+\.\d+)\s*$/, 1] ||
      raise(ConfigError, "#{app}/pubspec.yaml has no version.")
  end

  # The App Store Connect API key, with the variable names of
  # scripts/mobile-testflight.sh.
  def self.api_key(env, errors)
    path = file_variable(env, "ASC_KEY_PATH", "the App Store Connect API key (.p8)", errors)
    { key_filepath: path, key_id: text_variable(env, "ASC_KEY_ID", errors),
      issuer_id: text_variable(env, "ASC_ISSUER_ID", errors) }
  end

  def self.ios_config(env, root)
    errors = []
    key = api_key(env, errors)
    %w[GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT].each do |name|
      errors << "#{name} must be a whole number." unless env[name].to_s.match?(/\A[1-9]\d*\z/)
    end
    raise ConfigError, errors.join("\n") unless errors.empty?

    { api_key: key, version: version(root, "apps/mobile") }
  end

  # build_app options: export a signed .ipa from the archive that
  # mobile-testflight.sh signed ad hoc. Only the export gets the key: it signs
  # with the certificate in Apple's cloud, as in GH-21 decision 1. fastlane
  # gives `xcargs` to an archive too, so the key is in `export_xcargs`.
  #
  # A build for internal testing only can never go to App Review, so the
  # App Store lane needs its own build.
  def self.ios_build_options(root, work, api_key, internal_only: true)
    ios_archive_options(root, work).merge(
      skip_codesigning: false,
      skip_package_ipa: false,
      skip_build_archive: true,
      export_xcargs: [
        "-allowProvisioningUpdates",
        "-authenticationKeyPath", api_key[:key_filepath].shellescape,
        "-authenticationKeyID", api_key[:key_id].shellescape,
        "-authenticationKeyIssuerID", api_key[:issuer_id].shellescape
      ].join(" "),
      output_directory: work,
      output_name: "Atode.ipa",
      # The options of scripts/testflight.py export-options, but `export`:
      # pilot does the upload.
      export_options: {
        method: "app-store-connect",
        destination: "export",
        testFlightInternalTestingOnly: internal_only,
        teamID: TEAM,
        signingStyle: "automatic",
        manageAppVersionAndBuildNumber: false,
        uploadSymbols: true
      }
    )
  end

  def self.ios_archive_options(root, work)
    {
      workspace: File.join(root, "apps/mobile/ios/Runner.xcworkspace"),
      scheme: "Runner",
      configuration: "Release",
      destination: "generic/platform=iOS",
      archive_path: File.join(work, "Atode.xcarchive"),
      # Xcode does not sign: `mobile-testflight.sh sign-archive` does.
      skip_codesigning: true,
      skip_package_ipa: true,
      # The default is ~/Library/Logs/gym, which stays after the job.
      buildlog_path: File.join(work, "logs"),
      xcodebuild_formatter: "",
      suppress_xcode_output: true
    }
  end

  # scripts/testflight.py waits for the processing and prints the state, so
  # pilot does the upload only.
  def self.testflight_options(ipa)
    {
      ipa: ipa,
      apple_id: IOS_APP_STORE_ID,
      app_identifier: IOS_PACKAGE,
      skip_submission: true,
      skip_waiting_for_build_processing: true,
      distribute_external: false,
      notify_external_testers: false
    }
  end

  # Phase 2 of #159. It uploads the build only: the owner writes the listing,
  # submits it for review, and releases it in App Store Connect.
  def self.app_store_options(ipa, version)
    {
      ipa: ipa,
      app: IOS_APP_STORE_ID,
      app_identifier: IOS_PACKAGE,
      app_version: version,
      submit_for_review: false,
      automatic_release: false,
      skip_metadata: true,
      skip_screenshots: true,
      run_precheck_before_submit: false,
      # No HTML preview to confirm: there is no metadata.
      force: true
    }
  end

  def self.mac_config(env, root)
    errors = []
    key = api_key(env, errors)
    p12 = file_variable(env, "ATODE_DEVELOPER_ID_P12", "the Developer ID certificate (.p12)", errors)
    password = text_variable(env, "ATODE_DEVELOPER_ID_P12_PASSWORD", errors)
    raise ConfigError, errors.join("\n") unless errors.empty?

    mac_input(env, root).merge(api_key: key, p12: p12, p12_password: password)
  end

  # The .dmg of the build, with the ad hoc signed app.
  def self.mac_input(env, root)
    version = version(root, "apps/desktop")
    dmg = env["ATODE_MACOS_DMG"].to_s
    dmg = File.join(root, "build/desktop", mac_dmg(version)) if dmg.empty?
    unless File.file?(dmg)
      raise ConfigError, "There is no built .dmg. Run mise run desktop:package:macos, or set ATODE_MACOS_DMG."
    end

    { dmg: dmg, version: version }
  end

  def self.mac_dmg(version)
    "Atode-#{version}-macos-arm64.dmg"
  end

  # Every code object of the app, from the inside to the outside: Apple
  # advises against `codesign --deep` for signing. A signature seals what is
  # inside, so the app comes last.
  def self.sign_order(app)
    nested = Dir.glob(File.join(app, "Contents/**/*.{framework,dylib,xpc,appex,bundle,app}"))
                .reject { |path| File.symlink?(path) || path.include?("/Versions/Current/") }
                .select { |path| path.end_with?(".dylib") || code_bundle?(path) }
                .sort_by { |path| [-path.count("/"), path] }
    nested + [File.join(app, MAC_CLI), app]
  end

  # A resource bundle with no executable (Flutter plugins have them) is data.
  def self.code_bundle?(path)
    return true if path.end_with?(".framework", ".xpc", ".appex", ".app")

    File.directory?(File.join(path, "Contents/MacOS"))
  end

  # Only the app and the bundled CLI get entitlements.
  def self.entitlements(path, app, root)
    {
      app => File.join(root, "apps/desktop/macos/Runner/Release.entitlements"),
      File.join(app, MAC_CLI) => File.join(root, "fastlane/atode-cli.entitlements")
    }[path]
  end

  def self.codesign(path, identity:, keychain: nil, entitlements: nil)
    command = ["codesign", "--force", "--options", "runtime"]
    # An ad hoc signature (the rehearsal) cannot have an Apple timestamp.
    command << (identity == "-" ? "--timestamp=none" : "--timestamp")
    command += ["--keychain", keychain] if keychain
    command += ["--entitlements", entitlements] if entitlements
    command + ["--sign", identity, path]
  end

  def self.text_variable(env, name, errors)
    value = env[name].to_s
    errors << "Set #{name}." if value.empty?
    value
  end
  private_class_method :text_variable

  def self.file_variable(env, name, what, errors)
    path = env[name].to_s
    if path.empty?
      errors << "Set #{name} to #{what}."
    elsif !File.file?(path)
      errors << "#{name} names no file."
    end
    path
  end
  private_class_method :file_variable
end
