require "spec"
require "yaml"

# Returns one line for each library version or commit in the text that shard.lock does not hold.
# A name counts when the lock lists it. The README calls the shard `db` by its project name, crystal-db.
private def differences_from_lock(text : String, lock : String) : Array(String)
  version_by_library = YAML.parse(lock)["shards"].as_h.to_h do |name, entry|
    {name.as_s, entry["version"].as_s.partition('+').first}
  end
  version_by_library["crystal-db"] = version_by_library["db"] if version_by_library.has_key?("db")

  differences = [] of String
  text.scan(/([A-Za-z][\w-]*)(?: |\/blob\/)v?(\d+\.\d+\.\d+(?:-[a-z]+\.\d+)?)/) do |match|
    locked = version_by_library[match[1].downcase]?
    differences << "#{match[1]} #{match[2]}, locked #{locked}" if locked && locked != match[2]
  end
  text.scan(/\b[0-9a-f]{40}\b/) do |match|
    differences << "commit #{match[0]}" unless lock.includes?(match[0])
  end
  differences
end

describe "the library versions in the README" do
  lock = File.read("shard.lock")

  it "are the versions and commits in shard.lock" do
    differences_from_lock(File.read("README.md"), lock).should be_empty
  end

  context "with a small lock" do
    small_lock = <<-YAML
      version: 2.0
      shards:
        amber:
          version: 2.0.0-rc.1+git.commit.a946d294d17d771972dc0da7dd67af58824d6748
        beryl:
          version: 0.2.14
        db:
          version: 0.15.0
      YAML

    it "accepts equal versions, an equal commit, and names outside the lock" do
      text = "Amber 2.0.0-rc.1 (`a946d294d17d771972dc0da7dd67af58824d6748`), Beryl 0.2.14, crystal-db 0.15.0. Minecart 2025.11.25"
      differences_from_lock(text, small_lock).should be_empty
    end

    it "names a library that only another library requires" do
      differences_from_lock("pins Beryl 0.2.10.", small_lock).should eq(["Beryl 0.2.10, locked 0.2.14"])
    end

    it "names an older prerelease, also inside a link" do
      text = "Amber 2.0.0-beta.26 and https://github.com/amberframework/amber/blob/v2.0.0-rc.2/docs"
      differences_from_lock(text, small_lock).should eq(["Amber 2.0.0-beta.26, locked 2.0.0-rc.1", "amber 2.0.0-rc.2, locked 2.0.0-rc.1"])
    end

    it "names crystal-db, which the lock calls db" do
      differences_from_lock("crystal-db 0.14.0", small_lock).should eq(["crystal-db 0.14.0, locked 0.15.0"])
    end

    it "names a commit that the lock does not hold" do
      commit = "9a21a4b6ec97c81e07bc89ec1089742b19578eb5"
      differences_from_lock("Beryl 0.2.14 (`#{commit}`)", small_lock).should eq(["commit #{commit}"])
    end
  end
end
