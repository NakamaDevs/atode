# The settings of the Play lanes (GH67-AC3, AC4). Plain Ruby, so the tests
# run without Fastlane. The lanes read every credential from the
# environment. This code checks only that each one is set and that each
# file exists. It never reads a file and never puts a value in a message.
module AtodePlay
  PACKAGE = "com.nakamadevs.atode".freeze
  TRACK = "internal".freeze
  # Play takes only a draft release while the app was never published.
  STATUSES = %w[draft completed].freeze

  class ConfigError < StandardError; end

  def self.config(env, root)
    errors = []
    json_key = file_variable(env, "ATODE_PLAY_JSON_KEY_FILE", "the service account JSON file", errors)
    file_variable(env, "ATODE_ANDROID_KEYSTORE", "the upload keystore", errors)
    if env["ATODE_ANDROID_KEYSTORE_PASSWORD"].to_s.empty?
      errors << "Set ATODE_ANDROID_KEYSTORE_PASSWORD."
    end
    status = env["ATODE_PLAY_RELEASE_STATUS"].to_s
    status = "draft" if status.empty?
    unless STATUSES.include?(status)
      errors << "ATODE_PLAY_RELEASE_STATUS must be draft or completed."
    end
    build = env["ATODE_ANDROID_BUILD_NUMBER"].to_s
    if !build.empty? && build !~ /\A\d+\z/
      errors << "ATODE_ANDROID_BUILD_NUMBER must be a whole number."
    end
    version = File.read(File.join(root, "apps/mobile/pubspec.yaml"))[/^version:\s*(\d+\.\d+\.\d+)\s*$/, 1]
    errors << "apps/mobile/pubspec.yaml has no version." unless version
    raise ConfigError, errors.join("\n") unless errors.empty?

    {
      aab: File.join(root, "build/mobile/atode-mobile-#{version}.aab"),
      json_key: json_key,
      release_status: status,
      version: version,
    }
  end

  def self.upload_options(config, validate_only: false)
    {
      package_name: PACKAGE,
      track: TRACK,
      aab: config[:aab],
      json_key: config[:json_key],
      release_status: config[:release_status],
      validate_only: validate_only,
      skip_upload_apk: true,
      skip_upload_metadata: true,
      skip_upload_changelogs: true,
      skip_upload_images: true,
      skip_upload_screenshots: true,
    }
  end

  # Phase 2 of #159: copies one build of the internal track to a draft on the
  # production track. The owner starts the rollout in Play Console.
  def self.promote_config(env)
    errors = []
    json_key = file_variable(env, "ATODE_PLAY_JSON_KEY_FILE", "the service account JSON file", errors)
    build = env["ATODE_ANDROID_BUILD_NUMBER"].to_s
    errors << "Set ATODE_ANDROID_BUILD_NUMBER to the version code to promote." unless build.match?(/\A[1-9]\d*\z/)
    raise ConfigError, errors.join("\n") unless errors.empty?

    { json_key: json_key, version_code: build.to_i }
  end

  def self.promote_options(config)
    {
      package_name: PACKAGE,
      track: TRACK,
      track_promote_to: "production",
      track_promote_release_status: "draft",
      version_code: config[:version_code],
      json_key: config[:json_key],
      skip_upload_apk: true,
      skip_upload_aab: true,
      skip_upload_metadata: true,
      skip_upload_changelogs: true,
      skip_upload_images: true,
      skip_upload_screenshots: true,
    }
  end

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
