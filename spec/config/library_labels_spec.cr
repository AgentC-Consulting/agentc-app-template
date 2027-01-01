require "spec"
require "yaml"

# People and programs read the version labels in shard.yml and shard.lock, while
# Minecart installs by commit and ignores them. Each label must be the version
# the library declares in its own installed files.
private module LibraryLabel
  # Returns the label of every library shard.yml pins by commit, nil where it has
  # none. Minecart itself checks a library pinned by version alone.
  def self.in_manifest(text : String) : Hash(String, String?)
    file = YAML.parse(text)
    libraries = file["dependencies"].as_h.merge(file["development_dependencies"].as_h)
    libraries.select { |_, pin| pin["commit"]? }.to_h { |name, pin| {name.as_s, pin["version"]?.try(&.as_s)} }
  end

  # Returns the label of every library in shard.lock, without the commit after it.
  def self.in_lock(text : String) : Hash(String, String?)
    YAML.parse(text)["shards"].as_h.to_h { |name, pin| {name.as_s, pin["version"]?.try(&.as_s.split("+git.commit.").first)} }
  end

  # Names the libraries whose label is missing or differs from the declared version.
  def self.wrong(labels : Hash(String, String?), declared : Hash(String, String)) : Array(String)
    labels.compact_map { |name, label| name if label != declared[name] }
  end
end

describe "the version labels of the locked libraries" do
  locked = LibraryLabel.in_lock(File.read("shard.lock"))
  pinned = LibraryLabel.in_manifest(File.read("shard.yml"))
  declared = locked.keys.to_h { |name| {name, YAML.parse(File.read("lib/#{name}/shard.yml"))["version"].as_s} }

  it "equal the versions the installed libraries declare" do
    LibraryLabel.wrong(pinned, declared).should eq([] of String)
    LibraryLabel.wrong(locked, declared).should eq([] of String)
  end

  declared.each_key do |name|
    it "are refused for #{name} when older, newer or missing" do
      ["0.0.1", "99.0.0", nil].each do |label|
        LibraryLabel.wrong(declared.merge({name => label}), declared).should eq([name])
      end
    end
  end

  it "are read from both sections of shard.yml and from shard.lock" do
    LibraryLabel.in_manifest(<<-YAML).should eq({"one" => "1.0.0", "three" => nil})
      dependencies:
        one: {version: 1.0.0, commit: a1}
        two: {version: 2.0.0}
      development_dependencies:
        three: {commit: c3}
      YAML
    LibraryLabel.in_lock(<<-YAML).should eq({"one" => "1.0.0", "two" => "2.0.0", "three" => nil})
      shards:
        one: {version: 1.0.0+git.commit.a1}
        two: {version: 2.0.0}
        three: {git: here}
      YAML
  end
end
