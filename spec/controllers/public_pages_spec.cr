require "digest/sha256"
require "html"
require "./spec_helper"

class PublicPagesSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
end

# The JSON inside the page's <script type="importmap">.
private struct SignInImportMap
  include JSON::Serializable

  getter imports : Hash(String, String)
end

# What the page declares each address for, and the address itself. The import map
# declares Turbo too, which the browser requests only once a script imports it.
private SIGN_IN_ASSETS = [
  {"stylesheet", "/css/main.css"},
  {"apple-touch-icon", "/favicon.png"},
  {"icon", "/favicon.png"},
  {"icon", "/favicon.ico"},
  {"script", "/js/amber.js"},
  {"@hotwired/stimulus", "/vendor/stimulus-3.2.2.js"},
  {"@hotwired/turbo", "/vendor/turbo-7.3.0.js"},
  {"login_controller", "/javascript/login_controller-HASH.js"},
]

# The published files' SHA-256 values, the same as in bin/setup and the Dockerfile.
private VENDOR_SHA256 = {
  "/vendor/stimulus-3.2.2.js" => "23deecdac6f36c08e8f39fbed6b27f60c850cacad3a34eb71194462b7b1647f3",
  "/vendor/turbo-7.3.0.js"    => "22b55635ee2fa87f977c1deb6c1458603792eaf7d26a933be1e3172c2af7f78b",
}

# A tag's attributes, in double quotes, in single quotes or without quotes.
private def attributes_of(tag : String) : Hash(String, String)
  tag.scan(/([a-z-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/i).to_h do |attribute|
    {attribute[1].downcase, HTML.unescape(attribute[2]? || attribute[3]? || attribute[4])}
  end
end

private def list_of_local_assets(page : String) : Array({String, String})
  page_url = URI.parse("http://localhost/login")
  list_of_assets = page.scan(/<(?:script|link)\b(?:"[^"]*"|'[^']*'|[^"'>])*>/i).compact_map do |tag|
    attributes = attributes_of(tag[0])
    address = attributes["src"]? || attributes["href"]?
    {attributes["rel"]? || "script", address} if address
  end
  import_map = page[/<script type="importmap">(.*?)<\/script>/m, 1]
  list_of_assets.concat(SignInImportMap.from_json(import_map).imports.to_a)
  list_of_assets.compact_map do |purpose, address|
    url = page_url.resolve(address)
    {purpose, url.request_target} if {url.scheme, url.authority} == {page_url.scheme, page_url.authority}
  end
end

private def without_fingerprint(list_of_assets : Array({String, String})) : Array({String, String})
  list_of_assets.map { |purpose, address| {purpose, address.sub(/login_controller-[0-9a-f]+/, "login_controller-HASH")} }
end

private def expected_content?(address : String, body : String, file : String) : Bool
  published_sha256 = VENDOR_SHA256[address]?
  body == file && (published_sha256.nil? || Digest::SHA256.hexdigest(body) == published_sha256)
end

describe "Public Pages" do
  spec = PublicPagesSpec.new

  describe "GET /mcp/handshake" do
    it "announces tool support without a session" do
      response = spec.get("/mcp/handshake", HTTP::Headers{"Accept" => "application/json"})
      response.status_code.should eq(200)
      response.body.should contain(%("tools":{"supports":true}))
    end
  end

  describe "GET /" do
    it "renders the homepage without authentication" do
      response = spec.get("/")
      response.status_code.should eq(200)
    end

    it "is accessible to unauthenticated users" do
      response = spec.get("/")
      response.status_code.should_not eq(302) # Should not redirect to login
    end
  end

  describe "GET /login" do
    it "renders the login page" do
      response = spec.get("/login")
      response.status_code.should eq(200)
    end

    it "is accessible without authentication" do
      response = spec.get("/login")
      response.status_code.should eq(200)
      response.body.should contain("login")
      response.body.should contain("Sign in to your account")
      response.body.should contain(%(name="_csrf"))
      response.body.should contain("/javascript/login_controller-")
      response.body.should contain(%(integrity="sha384-))
    end

    it "serves every script, stylesheet and icon the page asks this app for" do
      list_of_assets = list_of_local_assets(spec.get("/login").body)

      list_of_assets.map(&.last).uniq!.each do |address|
        response = spec.get(address)
        response.status_code.should eq(200), "#{address} answered #{response.status_code}"
        expected_content?(address, response.body, File.read("public#{address}")).should be_true, "#{address} answered with other content"
      end
      without_fingerprint(list_of_assets).should eq(SIGN_IN_ASSETS)
    end

    it "notices a wrong, missing or extra address in the page" do
      page = spec.get("/login").body
      {
        "the two vendor addresses exchanged"    => page.gsub(/stimulus-3\.2\.2|turbo-7\.3\.0/) { |file| file.starts_with?("s") ? "turbo-7.3.0" : "stimulus-3.2.2" },
        "the sign-in script under another name" => page.sub(%("login_controller":), %("login":)),
        "no PNG icon"                           => page.sub(%(<link rel="icon" href="/favicon.png">), ""),
        "no Apple touch icon"                   => page.sub(%(<link rel="apple-touch-icon" href="/favicon.png">), ""),
      }.each do |fault, edited_page|
        edited_page.should_not eq(page), "#{fault}: the page is unchanged"
        without_fingerprint(list_of_local_assets(edited_page)).should_not eq(SIGN_IN_ASSETS), "#{fault}: nobody noticed"
      end
    end

    it "reads an address in every form the browser accepts" do
      {
        %(<script src="js/absent.js"></script>)                   => "/js/absent.js",
        %(<script src='/js/absent.js'></script>)                  => "/js/absent.js",
        %(<SCRIPT SRC=../js/absent.js></SCRIPT>)                  => "/js/absent.js",
        %(<script src="//localhost/js/absent.js?v=1"></script>)   => "/js/absent.js?v=1",
        %(<script src="https://localhost/js/absent.js"></script>) => nil,
        %(<script src="//cdn.example/js/absent.js"></script>)     => nil,
      }.each do |tag, address|
        page = %(<script type="importmap">{"imports":{}}</script>#{tag})
        list_of_local_assets(page).should eq(address ? [{"script", address}] : [] of {String, String}), tag
      end
    end

    it "refuses other bytes under a vendor file's name" do
      stimulus, turbo = VENDOR_SHA256.keys.map { |address| File.read("public#{address}") }
      expected_content?("/vendor/stimulus-3.2.2.js", stimulus, stimulus).should be_true
      expected_content?("/vendor/stimulus-3.2.2.js", turbo, turbo).should be_false
      expected_content?("/vendor/stimulus-3.2.2.js", stimulus + "\n", stimulus + "\n").should be_false
      expected_content?("/vendor/stimulus-3.2.2.js", stimulus, turbo).should be_false
    end
  end

  describe "Public routes accessibility" do
    it "allows access to marketing pages without authentication" do
      public_routes = ["/", "/login"]

      public_routes.each do |route|
        response = spec.get(route)
        response.status_code.should_not eq(302), "Route #{route} should not redirect"
        response.status_code.should eq(200), "Route #{route} should be accessible"
      end
    end
  end
end
