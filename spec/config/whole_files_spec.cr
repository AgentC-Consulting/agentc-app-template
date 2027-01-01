require "spec"
require "yaml"
require "beryl"
require "./library_pins_spec"

# The files that decide what is installed, built and tested are compared whole with
# whole_files.yml, this app's one declaration: a file's text without the values that
# an upgrade changes has the declared SHA-256, and each value equals its source.
# shard.lock is the source of the pins, the installed library of its version. The
# checksums in shard.lock belong to `minecart install --frozen`. Every app carries
# this same file. CHECKOUT names the folder of the files when it is not this one.
private module WholeFiles
  FULL_COMMIT = /\A[0-9a-f]{40}\z/
  VERSION     = /\b(?:v?\d+(?:\.\d+)+(?:-\w+(?:[.-]\w+)*)?\+?|PostgreSQL \d+)/
  LINK        = /\]\(([^)\s]+)\)|(https?:\/\/[^\s)>"'`]+)/
  # Minecart writes this line first when shard.override.yml replaces a library,
  # and a comment beside each library it replaces.
  OVERRIDE_NOTICE = "# NOTICE: This lockfile contains some overrides from shard.override.yml\n"

  struct Library
    include YAML::Serializable
    include YAML::Serializable::Strict
    getter repository : String
    # Why shard.lock holds this library by release and checksum.
    getter without_commit : String?
    # The commit of a library that shard.yml does not name: another one asks for it.
    getter commit : String?
    # The comment beside the commit in shard.yml, while the pin is that commit.
    getter comment = {} of String => String
  end

  struct Guide
    include YAML::Serializable
    include YAML::Serializable::Strict
    getter versions : Array(String)
    getter links : Array(String)
  end

  struct Declaration
    include YAML::Serializable
    include YAML::Serializable::Strict
    getter sha256 : Hash(String, String)
    getter texts : Hash(String, Array(String))
    getter guides : Hash(String, Guide)
    getter libraries : Hash(String, Library)

    def paths : Array(String)
      (sha256.keys + guides.keys + texts.values.flatten + ["shard.lock"]).uniq!
    end
  end

  struct InstalledSource
    include YAML::Serializable
    getter version : String?
  end

  # One line for each fault. *files* holds each text by its path, *installed* the
  # version each installed library declares, *exists* tells whether a path is there.
  def self.faults(files : Hash(String, String), declaration : Declaration, installed : Hash(String, String?), exists : String -> Bool) : Array(String)
    lock = files["shard.lock"]
    pins = LibraryPins.pins(lock)
    replaced = files["shard.override.yml"]?.try { |text| LibraryPins::Manifest.from_yaml(text).dependencies.keys } || [] of String
    lock_faults(lock, pins, declaration.libraries, installed, replaced) +
      manifest_faults(files["shard.yml"], pins, declaration.libraries) +
      text_faults(files, pins, declaration) +
      guide_faults(files, declaration.guides, exists)
  rescue error : YAML::ParseException
    ["shard.yml or shard.lock cannot be read: #{error.message}"]
  end

  # shard.lock, written again from its pins and the declared repositories.
  private def self.lock_faults(lock, pins, libraries, installed, replaced) : Array(String)
    faults = [] of String
    checksums = LibraryPins::Lock.from_yaml(lock).shards.transform_values(&.["checksum"]?.to_s)
    entries = pins.keys.sort!.map do |name|
      pin, library = pins[name], libraries[name]?
      faults << "#{name}: shard.lock has the version #{pin.version}, the installed library #{installed[name]?}" if pin.version != installed[name]?
      faults << "#{name}: shard.lock has no SHA-256 checksum" unless checksums[name].matches?(/\Asha256-v2:[0-9a-f]{64}\z/)
      if library.nil?
        faults << "#{name}: in shard.lock and not declared"
      elsif library.without_commit
        faults << "#{name}: declared without a commit, and shard.lock has one" unless pin.commit.empty?
      elsif !pin.commit.matches?(FULL_COMMIT)
        faults << "#{name}: shard.lock has no full commit"
      end
      version = pin.commit.empty? ? pin.version : "#{pin.version}+git.commit.#{pin.commit}"
      "  #{name}:#{" # Overridden" if replaced.includes?(name)}\n    git: #{library.try(&.repository)}\n    version: #{version}\n    checksum: #{checksums[name]}\n"
    end
    libraries.each do |name, library|
      faults << "#{name}: declared and not in shard.lock" unless pins.has_key?(name)
      faults << "#{name}: declared without a commit and without a reason" if library.without_commit.try(&.blank?)
    end
    faults << "shard.lock: differs from its own pins in the declared repositories" if lock != "#{OVERRIDE_NOTICE unless replaced.empty?}version: 2.0\nshards:\n#{entries.join('\n')}\n"
    faults
  end

  private def self.manifest_faults(manifest, pins, libraries) : Array(String)
    _, unmatched = without_pins(manifest, pins, libraries)
    unmatched.map! { |name| "#{name}: shard.yml lacks the version, the commit or the comment that belongs to the pin in shard.lock" }
    pins.each do |name, pin|
      library = libraries[name]?
      next if pin.commit.empty? || manifest.includes?("\n  #{name}:\n") || library.try(&.without_commit) || pin.commit == library.try(&.commit)
      unmatched << "#{name}: shard.yml does not name it, and its commit #{pin.commit} is not declared"
    end
    unmatched
  end

  # shard.yml without the version and commit line of each pin, and the libraries
  # that lack one of the two. A line is taken out once, so a second one stays.
  def self.without_pins(manifest : String, pins : Hash(String, LibraryPins::Pin), libraries : Hash(String, Library)) : {String, Array(String)}
    left = {} of String => Array(String)
    name = ""
    text = String.build do |rest|
      manifest.each_line(chomp: false) do |line|
        if entry = line.match(/\A  ([\w.-]+):\n\z/)
          name = entry[1]
          if pin = pins[name]?
            comment = libraries[name]?.try(&.comment[pin.commit]?)
            left[name] ||= ["    version: \"#{pin.version}\"\n", "    commit: #{pin.commit}#{" # #{comment}" if comment}\n"]
          end
        elsif !line.starts_with?("    ")
          name = ""
        end
        rest << line unless left[name]?.try(&.delete(line))
      end
    end
    {text, left.reject { |_, lines| lines.empty? }.keys}
  end

  private def self.text_faults(files, pins, declaration) : Array(String)
    faults = [] of String
    declaration.sha256.each do |path, declared|
      text = path == "shard.yml" ? without_pins(files[path], pins, declaration.libraries).first : files[path]
      found = Beryl::Crypto::V1::SHA256.digest(text.to_slice).hexstring
      faults << "#{path}: its text changed. When that is meant, declare\n  #{path}: #{found}" if found != declared
    end
    declaration.texts.each do |text, paths|
      paths.each { |path| faults << "#{path}: lacks #{text}" unless files[path].includes?(text) }
    end
    faults
  end

  private def self.guide_faults(files, guides, exists) : Array(String)
    guides.flat_map do |path, guide|
      versions = files[path].scan(VERSION).map(&.[0])
      links = files[path].scan(LINK).map { |link| link[1]? || link[2] }
      faults = [] of String
      faults << "#{path}: names the versions #{versions}, declared are #{guide.versions}" if versions != guide.versions
      faults << "#{path}: has the links #{links}, declared are #{guide.links}" if links != guide.links
      links.each do |link|
        target = link.partition('#').first
        faults << "#{path}: links to #{target}, which is missing" unless target.empty? || target.matches?(/\A\w+:/) || exists.call(target)
      end
      faults
    end
  end
end

# This app's own files, and the changes that the examples below make to them.
private module WholeFileWalk
  ROOT        = ENV["CHECKOUT"]? || "."
  DECLARATION = WholeFiles::Declaration.from_yaml(File.read("#{ROOT}/spec/config/whole_files.yml"))
  FILES       = DECLARATION.paths.to_h { |path| {path, File.read("#{ROOT}/#{path}")} }
  INSTALLED   = Dir.glob("lib/*/shard.yml").to_h { |path| {path.split('/')[1], WholeFiles::InstalledSource.from_yaml(File.read(path)).version} }

  def self.faults(changed = {} of String => String, declaration = DECLARATION, installed = INSTALLED, missing = "") : Array(String)
    WholeFiles.faults(FILES.merge(changed), declaration, installed, ->(path : String) { path != missing && File.exists?("#{ROOT}/#{path}") })
  end

  def self.declaration(& : String -> String) : WholeFiles::Declaration
    WholeFiles::Declaration.from_yaml(yield File.read("#{ROOT}/spec/config/whole_files.yml"))
  end

  # *line* with its last character changed to another one that YAML and hexadecimal allow.
  def self.altered(line : String) : String
    text = line.chomp
    "#{text.rchop}#{text.ends_with?('a') ? 'b' : 'a'}#{line[text.size..]}"
  end

  # The libraries that shard.yml holds by commit.
  def self.pinned : Array(String)
    LibraryPins.pins(FILES["shard.lock"]).select { |name, pin| !pin.commit.empty? && FILES["shard.yml"].includes?("\n  #{name}:\n") }.keys
  end

  # Both shard files after our release program moved *name* to another release: it
  # takes the old lines out with their comments and writes two after the name.
  def self.upgrade(name : String) : Hash(String, String)
    pin = LibraryPins.pins(FILES["shard.lock"])[name]
    entry = FILES["shard.yml"].match!(/^  #{Regex.escape(name)}:\n(?:    [^\n]*\n)+/m)[0]
    kept = entry.lines(chomp: false)[1..].reject(&.matches?(/\A    (version|commit):/)).join
    {
      "shard.yml"  => FILES["shard.yml"].sub(entry, "  #{name}:\n    version: \"99.1.0\"\n    commit: #{"c" * 40}\n#{kept}"),
      "shard.lock" => FILES["shard.lock"].sub("#{pin.version}+git.commit.#{pin.commit}", "99.1.0+git.commit.#{"c" * 40}"),
    }
  end
end

describe "the files that decide what is installed, built and tested" do
  it "are the ones whole_files.yml declares" do
    WholeFileWalk.faults.should eq([] of String)
  end

  it "are refused with any line gone, repeated or altered" do
    cases = 0
    (WholeFileWalk::DECLARATION.sha256.keys + ["shard.lock"]).each do |path|
      lines = WholeFileWalk::FILES[path].lines(chomp: false)
      lines.each_with_index do |line, index|
        {"gone" => "", "repeated" => line + line, "altered" => WholeFileWalk.altered(line)}.each do |change, replacement|
          text = (lines[0, index] + [replacement] + lines[index + 1..]).join
          noticed = !WholeFileWalk.faults({path => text}).empty?
          # The frozen install compares a well-formed checksum with the library.
          left_to_the_installer = change == "altered" && line.starts_with?("    checksum: ")
          fail "#{path}:#{index + 1} #{change}: #{noticed ? "refused" : "accepted"}" if noticed == left_to_the_installer
          cases += 1
        end
      end
    end
    cases.should eq(3 * (WholeFileWalk::DECLARATION.sha256.keys + ["shard.lock"]).sum { |path| WholeFileWalk::FILES[path].lines.size })
  end

  it "are refused when a guide loses, repeats, alters or gains a version or a link" do
    WholeFileWalk::DECLARATION.guides.each do |path, guide|
      text = WholeFileWalk::FILES[path]
      (guide.versions + guide.links).uniq!.each do |value|
        ["", "#{value} #{value}", "#{value}0"].each do |replacement|
          changed = text.includes?("](#{value})") ? text.sub("](#{value})", replacement.empty? ? "" : "](#{replacement.sub(' ', ") [x](")})") : text.sub(value, replacement)
          WholeFileWalk.faults({path => changed}).should_not be_empty, "#{path}: #{value} as #{replacement.inspect}"
        end
      end
      ["Grant 0.32.5", "Grant v1.0.0", "PostgreSQL 16", "https://example.com", "[x](missing.md)"].each do |addition|
        WholeFileWalk.faults({path => "#{text}#{addition}\n"}).should_not be_empty
      end
    end
  end

  it "are refused when a file that a guide links to is gone" do
    WholeFileWalk::DECLARATION.guides.each do |path, guide|
      targets = guide.links.map(&.partition('#').first).reject { |target| target.empty? || target.matches?(/\A\w+:/) }
      targets.uniq.each do |target|
        WholeFileWalk.faults(missing: target).should contain("#{path}: links to #{target}, which is missing")
      end
    end
  end

  it "give the faults of two changed files together" do
    changes = WholeFileWalk::FILES.keys.map { |path| {path => "#{WholeFileWalk::FILES[path]}# PostgreSQL 1\n"} }
    changes.each_combination(2) do |(one, two)|
      WholeFileWalk.faults(one.merge(two)).sort.should eq((WholeFileWalk.faults(one) + WholeFileWalk.faults(two)).sort)
    end
  end

  it "stay accepted when the release program upgrades a library in both shard files" do
    WholeFileWalk.pinned.should_not be_empty
    WholeFileWalk.pinned.each do |name|
      files = WholeFileWalk.upgrade(name)
      installed = WholeFileWalk::INSTALLED.merge({name => "99.1.0"})
      WholeFileWalk.faults(files, installed: installed).should eq([] of String)
      WholeFileWalk.faults(files).should eq(["#{name}: shard.lock has the version 99.1.0, the installed library #{WholeFileWalk::INSTALLED[name]}"])
      files.each { |path, text| WholeFileWalk.faults({path => text}, installed: installed).should_not be_empty }
    end
  end

  it "keep the comment beside a commit exactly while the pin is that commit" do
    WholeFileWalk::DECLARATION.libraries.each do |name, library|
      library.comment.each do |commit, comment|
        # After an upgrade the pin is another commit, and the comment is gone with the old one.
        if LibraryPins.pins(WholeFileWalk::FILES["shard.lock"])[name].commit == commit
          WholeFileWalk.faults({"shard.yml" => WholeFileWalk::FILES["shard.yml"].sub("#{commit} # #{comment}", commit)}).should_not be_empty
        end
        files = WholeFileWalk.upgrade(name)
        files["shard.yml"] = files["shard.yml"].sub("c" * 40, "#{"c" * 40} # #{comment}")
        WholeFileWalk.faults(files, installed: WholeFileWalk::INSTALLED.merge({name => "99.1.0"})).should_not be_empty
      end
    end
  end

  it "hold each pin by 40 lowercase hexadecimal digits, also when both shard files agree" do
    WholeFileWalk.pinned.each do |name|
      commit = LibraryPins.pins(WholeFileWalk::FILES["shard.lock"])[name].commit
      [commit.rchop, "#{commit}a", "#{commit.rchop}g", commit.sub(/[a-f]/, &.upcase), "v1.0.0"].each do |other|
        files = {"shard.yml", "shard.lock"}.to_h { |path| {path, WholeFileWalk::FILES[path].sub(commit, other)} }
        WholeFileWalk.faults(files).should contain("#{name}: shard.lock has no full commit")
      end
    end
  end

  it "are refused when the declaration lacks, adds or empties a library" do
    lock = WholeFileWalk::FILES["shard.lock"]
    WholeFileWalk::DECLARATION.libraries.each do |name, library|
      without = WholeFileWalk.declaration(&.sub(/^  #{Regex.escape(name)}:\n(?:    [^\n]*\n)+/m, ""))
      WholeFileWalk.faults(declaration: without).should contain("#{name}: in shard.lock and not declared")
      next unless reason = library.without_commit
      version = "  #{name}:\n    git: #{library.repository}\n    version: #{LibraryPins.pins(lock)[name].version}"
      WholeFileWalk.faults({"shard.lock" => lock.sub(version, "#{version}+git.commit.#{"c" * 40}")}).should eq(["#{name}: declared without a commit, and shard.lock has one"])
      ["\"\"", "\" \"", "~"].each do |empty|
        WholeFileWalk.faults(declaration: WholeFileWalk.declaration(&.sub("without_commit: #{reason}", "without_commit: #{empty}"))).should_not be_empty
      end
    end
    added = WholeFileWalk.declaration(&.sub("\nlibraries:\n", "\nlibraries:\n  nobody:\n    repository: here\n"))
    WholeFileWalk.faults(declaration: added).should eq(["nobody: declared and not in shard.lock"])
  end

  it "are refused when a checksum is not one of SHA-256" do
    lock = WholeFileWalk::FILES["shard.lock"]
    LibraryPins::Lock.from_yaml(lock).shards.each do |name, entry|
      checksum = entry["checksum"]
      ["sha256-v2", checksum.rchop, "#{checksum}a", "#{checksum.rchop}g", checksum.sub("sha256-v2:", "md5:")].each do |other|
        WholeFileWalk.faults({"shard.lock" => lock.sub(checksum, other)}).should contain("#{name}: shard.lock has no SHA-256 checksum")
      end
    end
  end

  it "are refused when only shard.lock holds a library's commit, until the commit is declared" do
    WholeFileWalk.pinned.each do |name|
      commit = LibraryPins.pins(WholeFileWalk::FILES["shard.lock"])[name].commit
      unnamed = {"shard.yml" => WholeFileWalk::FILES["shard.yml"].sub("\n  #{name}:\n", "\n  #{name}-other:\n")}
      fault = "#{name}: shard.yml does not name it, and its commit #{commit} is not declared"
      WholeFileWalk.faults(unnamed).should contain(fault)
      {commit => false, WholeFileWalk.altered(commit) => true}.each do |declared, refused|
        declaration = WholeFileWalk.declaration(&.sub("\n  #{name}:\n    repository:", "\n  #{name}:\n    commit: #{declared}\n    repository:"))
        WholeFileWalk.faults(unnamed, declaration).includes?(fault).should eq(refused)
      end
    end
  end

  it "mark in shard.lock exactly the libraries that shard.override.yml replaces" do
    lock = WholeFileWalk::FILES["shard.lock"].lchop(WholeFiles::OVERRIDE_NOTICE).gsub(" # Overridden", "")
    fault = "shard.lock: differs from its own pins in the declared repositories"
    WholeFileWalk.faults({"shard.override.yml" => "dependencies: {}\n", "shard.lock" => lock}).should_not contain(fault)
    WholeFileWalk.pinned.each do |name|
      override = "dependencies:\n  #{name}:\n    commit: #{"c" * 40}\n"
      marked = lock.sub("\n  #{name}:\n", "\n  #{name}: # Overridden\n")
      {lock => true, marked => true, WholeFiles::OVERRIDE_NOTICE + lock => true, WholeFiles::OVERRIDE_NOTICE + marked => false}.each do |text, refused|
        WholeFileWalk.faults({"shard.override.yml" => override, "shard.lock" => text}).includes?(fault).should eq(refused)
      end
    end
  end

  it "keep each declared text, also when the SHA-256 follows the change" do
    WholeFileWalk::DECLARATION.texts.each do |text, paths|
      paths.each do |path|
        WholeFileWalk.faults({path => WholeFileWalk::FILES[path].gsub(text, "")}).should contain("#{path}: lacks #{text}")
      end
    end
  end

  it "give the line to declare when a text changed" do
    WholeFileWalk.faults({"Dockerfile" => "FROM scratch\n"}).first.should eq(
      "Dockerfile: its text changed. When that is meant, declare\n  Dockerfile: bb57c7da220a8753d7bdabac0d3afdb6efa742e4c736c5bc93ab40dfd5e23b9b")
  end
end
