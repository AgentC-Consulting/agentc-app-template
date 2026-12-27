require "gemma"
require "gemma/grant"

# Configure Gemma file attachment system
Gemma.configure do |config|
  # Development and Test: Use filesystem storage
  if Amber.env.development? || Amber.env.test?
    # Cache storage for temporary uploads
    config.storages["cache"] = Gemma::Storage::FileSystem.new(
      "public/uploads/cache",
      prefix: "cache"
    )

    # Permanent storage
    config.storages["store"] = Gemma::Storage::FileSystem.new(
      "public/uploads"
    )
  end

  # Production: Use S3-compatible storage
  if Amber.env.production?
    region = ENV["S3_REGION"]? || raise "Missing S3_REGION"
    key = ENV["S3_KEY"]? || raise "Missing S3_KEY"
    secret = ENV["S3_SECRET"]? || raise "Missing S3_SECRET"
    bucket = ENV["S3_BUCKET"]? || raise "Missing S3_BUCKET"
    client = Gemma::Storage::S3::Client.new(region, key, secret, endpoint: ENV["S3_ENDPOINT"]?)
    config.storages["cache"] = Gemma::Storage::S3.new(bucket: bucket, client: client, prefix: "cache")
    config.storages["store"] = Gemma::Storage::S3.new(bucket: bucket, client: client, prefix: "uploads", public: true)
  end
end

# Load Gemma plugins
# Note: Plugin API may vary by Gemma version
# Uncomment and adjust based on your Gemma version's plugin system
#
# class ApplicationUploader < Gemma
#   # Determine MIME type from file contents
#   load_plugin(
#     Gemma::Plugins::DetermineMimeType,
#     analyzer: Gemma::Plugins::DetermineMimeType::Tools::File
#   )
#
#   # Store image dimensions (requires fastimage shard)
#   # load_plugin(
#   #   Gemma::Plugins::StoreDimensions,
#   #   analyzer: Gemma::Plugins::StoreDimensions::Tools::FastImage
#   # )
#
#   finalize_plugins!
# end

# Gemma Grant Integration features:
# - has_one_attached :field_name - Single file attachment
# - has_many_attached :field_name - Multiple file attachments
# - validate_file_size_of :field_name, maximum: 5.megabytes
# - validate_content_type_of :field_name, accept: ["image/jpeg", "image/png"]
#
# Usage in models:
#   include Gemma::Grant::Attachable
#   include Gemma::Grant::AttachmentValidators
#   column avatar_data : JSON::Any?
#   has_one_attached :avatar
