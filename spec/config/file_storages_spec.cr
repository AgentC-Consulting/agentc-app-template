require "http/server"
require "../spec_helper"

# A bucket in memory. It answers the requests that Gemma sends to S3.
private class BucketInMemory
  getter contents_by_path = {} of String => String
  getter list_of_public_paths = [] of String
  getter list_of_signers = [] of String
  getter address : String

  def initialize
    @server = HTTP::Server.new { |context| answer(context) }
    @address = "http://#{@server.bind_tcp("127.0.0.1", 0)}"
    spawn { @server.listen }
  end

  def close : Nil
    @server.close
  end

  private def answer(context : HTTP::Server::Context) : Nil
    request = context.request
    list_of_signers << request.headers["Authorization"][/Credential=([^,]+)/, 1].sub(/\d{8}/, "DAY")
    case request.method
    when "PUT"
      contents_by_path[request.path] = request.body.try(&.gets_to_end) || ""
      list_of_public_paths << request.path if request.headers["x-amz-acl"]? == "public-read"
    when "GET"
      if contents = contents_by_path[request.path]?
        context.response.print(contents)
      else
        context.response.status = :not_found
      end
    else
      context.response.status = :method_not_allowed
    end
  end
end

private def with_s3_settings(settings : Hash(String, String), &) : Nil
  names = {"S3_REGION", "S3_KEY", "S3_SECRET", "S3_BUCKET", "S3_ENDPOINT"}
  before = names.map { |name| ENV[name]? }
  names.each { |name| ENV[name] = settings[name]? }
  yield
ensure
  names.try &.each_with_index { |name, index| ENV[name] = before.try &.[index] }
end

private def s3_settings(endpoint : String = "http://127.0.0.1:9") : Hash(String, String)
  {"S3_REGION" => "a-region", "S3_KEY" => "agentc-placeholder:key", "S3_SECRET" => "agentc-placeholder:secret", "S3_BUCKET" => "a-bucket", "S3_ENDPOINT" => endpoint}
end

private def read(storage : Gemma::Storage::Base, location : String) : String
  file = storage.open_file_for_reading(location)
  file.gets_to_end
ensure
  file.try(&.close)
end

describe FileStorages do
  # The names are the ones that rows saved with Gemma 0.7 hold.
  {"cache" => "public/uploads/cache/cache", "store" => "public/uploads"}.each do |saved_name, folder|
    it "keeps the files of #{saved_name.inspect} in #{folder}" do
      old_file = "#{Random::Secure.hex(8)}.txt"
      new_file = "people/#{Random::Secure.hex(8)}.txt"
      storage = Gemma.find_storage_named(saved_name)
      begin
        File.write(File.join(folder, old_file), "uploaded before")
        row = %({"id":"#{old_file}","storage_key":"#{saved_name}","metadata":{"filename":"note.txt"}})
        Gemma.load_stored_file_from_trusted_json(row).open_for_reading(&.gets_to_end).should eq("uploaded before")

        storage.write_file(IO::Memory.new("uploaded now"), new_file)
        File.read(File.join(folder, new_file)).should eq("uploaded now")
        read(storage, new_file).should eq("uploaded now")
      ensure
        storage.delete_file_at(old_file)
        storage.delete_file_at(new_file)
      end
    end
  end

  it "keeps the keys cache/ and uploads/ in the bucket and makes only saved files public" do
    bucket = BucketInMemory.new
    with_s3_settings(s3_settings(bucket.address)) do
      storages = FileStorages.for_environment("production").should_not be_nil
      {"cache" => storages.temporary, "uploads" => storages.permanent}.each do |prefix, storage|
        bucket.contents_by_path["/a-bucket/#{prefix}/old.txt"] = "uploaded before to #{prefix}"
        read(storage, "old.txt").should eq("uploaded before to #{prefix}")

        storage.write_file(IO::Memory.new("uploaded now to #{prefix}"), "people/new.txt")
        bucket.contents_by_path["/a-bucket/#{prefix}/people/new.txt"]?.should eq("uploaded now to #{prefix}")
        read(storage, "people/new.txt").should eq("uploaded now to #{prefix}")
      end
    end
    bucket.contents_by_path.size.should eq(4)
    bucket.list_of_public_paths.should eq(["/a-bucket/uploads/people/new.txt"])
    bucket.list_of_signers.uniq.should eq(["agentc-placeholder:key/DAY/a-region/s3/aws4_request"])
  ensure
    bucket.try(&.close)
  end

  it "uses Amazon's own address when S3_ENDPOINT is missing" do
    with_s3_settings(s3_settings.reject("S3_ENDPOINT")) do
      storages = FileStorages.for_environment("production").should_not be_nil
      storages.permanent.url_of_file_at("old.txt").should eq("https://a-bucket.s3.a-region.amazonaws.com/uploads/old.txt")
    end
  end

  {"S3_REGION", "S3_KEY", "S3_SECRET", "S3_BUCKET"}.each do |name|
    it "names #{name} when production misses it" do
      with_s3_settings(s3_settings.reject(name)) do
        expect_raises(Exception, "Missing #{name}") { FileStorages.for_environment("production") }
      end
    end
  end

  it "keeps files on disk in development and sets up nothing for an unknown environment" do
    development = FileStorages.for_environment("development").should_not be_nil
    development.temporary.as(Gemma::Storage::FileSystem).absolute_storage_directory.should eq(File.expand_path("public/uploads/cache/cache"))
    development.permanent.as(Gemma::Storage::FileSystem).absolute_storage_directory.should eq(File.expand_path("public/uploads"))
    FileStorages.for_environment("staging").should be_nil
  end
end
