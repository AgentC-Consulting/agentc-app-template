require "spec"
require "yaml"

# What shard.yml asks for is what shard.lock holds: each library is in the lock,
# a commit is the lock's commit, and a version without an operator is the lock's
# version. A range such as "~> 1.2" is left to `minecart install --frozen`.
module LibraryPins
  alias Entries = Hash(String, Hash(String, String))

  struct Manifest
    include YAML::Serializable
    getter dependencies = Entries.new
    getter development_dependencies = Entries.new
  end

  struct Lock
    include YAML::Serializable
    getter shards : Entries
  end

  # The version and the commit that shard.lock holds; the commit is empty for a
  # library that is held by release and checksum.
  record Pin, version : String, commit : String

  def self.pins(lock : String) : Hash(String, Pin)
    Lock.from_yaml(lock).shards.transform_values do |entry|
      version, _, commit = entry["version"]?.to_s.partition("+git.commit.")
      Pin.new(version, commit)
    end
  end

  def self.faults(manifest : String, lock : String) : Array(String)
    pins = pins(lock)
    file = Manifest.from_yaml(manifest)
    [file.dependencies, file.development_dependencies].flat_map(&.to_a).compact_map do |name, entry|
      pin = pins[name]?
      version, commit = entry["version"]?, entry["commit"]?
      if pin.nil?
        "#{name}: missing from shard.lock"
      elsif commit && commit != pin.commit
        "#{name}: shard.yml and shard.lock have different commits"
      elsif version && version.matches?(/\A\d/) && without_zeros(version) != without_zeros(pin.version)
        "#{name}: shard.yml and shard.lock have different versions"
      end
    end
  end

  # Minecart reads 1.2 and 1.2.0 as the same version.
  private def self.without_zeros(version : String) : String
    version.sub(/(\.0)+\z/, "")
  end
end

# The states of one library, declared once: what shard.yml asks for, and the
# locked pins that answer it.
private module LibraryPinWalk
  RIGHT = "a" * 40
  OTHER = "b" * 40

  VERSIONS = {
    ""       => ["1.2.0", "1.1.9"],
    "1.2.0"  => ["1.2.0"],
    "1.2"    => ["1.2.0"],
    "1.1.9"  => ["1.1.9"],
    "~> 1.1" => ["1.2.0", "1.1.9"],
    "*"      => ["1.2.0", "1.1.9"],
  }
  COMMITS = {"" => ["", RIGHT, OTHER], RIGHT => [RIGHT], OTHER => [OTHER], RIGHT[0, 7] => [] of String}

  record State, version : String, commit : String, pin : LibraryPins::Pin? do
    def manifest(name : String) : String
      fields = ["github: example/#{name}"]
      fields << "version: \"#{version}\"" unless version.empty?
      fields << "commit: #{commit}" unless commit.empty?
      "  #{name}: {#{fields.join(", ")}}\n"
    end

    def lock(name : String) : String
      pin = @pin
      return "" unless pin
      "  #{name}: {git: here, version: \"#{pin.version}#{"+git.commit.#{pin.commit}" unless pin.commit.empty?}\"}\n"
    end

    def faults(name : String) : Array(String)
      pin = @pin
      return ["#{name}: missing from shard.lock"] unless pin
      return ["#{name}: shard.yml and shard.lock have different commits"] unless COMMITS[commit].includes?(pin.commit)
      return ["#{name}: shard.yml and shard.lock have different versions"] unless VERSIONS[version].includes?(pin.version)
      [] of String
    end
  end

  def self.states : Array(State)
    pins = ["1.2.0", "1.1.9"].flat_map { |version| ["", RIGHT, OTHER].map { |commit| LibraryPins::Pin.new(version, commit).as(LibraryPins::Pin?) } }
    pins << nil
    VERSIONS.keys.flat_map { |version| COMMITS.keys.flat_map { |commit| pins.map { |pin| State.new(version, commit, pin) } } }
  end
end

describe "the libraries in shard.yml" do
  it "are the ones shard.lock holds" do
    LibraryPins.faults(File.read("shard.yml"), File.read("shard.lock")).should eq([] of String)
  end

  it "are compared in every state of one and of two libraries" do
    states = LibraryPinWalk.states
    states.size.should eq(168)
    states.each_cartesian(states) do |one, two|
      manifest = "dependencies:\n#{one.manifest("one")}development_dependencies:\n#{two.manifest("two")}"
      lock = "shards:\n  other: {git: here, version: 1.0.0}\n#{one.lock("one")}#{two.lock("two")}"
      LibraryPins.faults(manifest, lock).should eq(one.faults("one") + two.faults("two"))
    end
  end

  it "may be none" do
    LibraryPins.faults("name: app\n", "shards: {}\n").should eq([] of String)
  end
end
