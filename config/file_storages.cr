require "gemma"

# Decides where uploaded files are kept in each environment.
#
# A saved row holds a file's name without its folder. Changing a folder or a
# key prefix here hides every file that was uploaded before the change.
module FileStorages
  # Holds new uploads until their record is saved, and then the saved files.
  record Pair, temporary : Gemma::Storage::Base, permanent : Gemma::Storage::Base

  # Returns nil for an environment that has no storage of its own.
  def self.for_environment(name : String) : Pair?
    case name
    when "development", "test" then on_disk
    when "production"          then in_bucket
    end
  end

  # Files go to `public/uploads/cache/cache` and then to `public/uploads`.
  private def self.on_disk : Pair
    Pair.new(
      temporary: Gemma::Storage::FileSystem.new("public/uploads/cache", subdirectory: "cache"),
      permanent: Gemma::Storage::FileSystem.new("public/uploads"),
    )
  end

  # Objects get the keys `cache/<name>` and then `uploads/<name>`. Anyone can
  # read a saved file; an upload whose record is not saved yet stays private.
  private def self.in_bucket : Pair
    region = ENV["S3_REGION"]? || raise "Missing S3_REGION"
    key = ENV["S3_KEY"]? || raise "Missing S3_KEY"
    secret = ENV["S3_SECRET"]? || raise "Missing S3_SECRET"
    bucket = ENV["S3_BUCKET"]? || raise "Missing S3_BUCKET"
    client = Gemma::Storage::S3::Client.new(region, key, secret, endpoint_url: ENV["S3_ENDPOINT"]?)
    Pair.new(
      temporary: Gemma::Storage::S3.new(bucket_name: bucket, client: client, key_prefix: "cache"),
      permanent: Gemma::Storage::S3.new(bucket_name: bucket, client: client, key_prefix: "uploads", are_files_public: true),
    )
  end
end
