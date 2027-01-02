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

# Every script, stylesheet and icon address a page makes the browser request.
private def asset_addresses(page : String) : Array(String)
  tags = page.scan(/<(?:script|link)\b[^>]*\s(?:src|href)="([^"]+)"/).map { |tag| tag[1] }
  import_map = page[/<script type="importmap">(.*?)<\/script>/m, 1]
  (tags + SignInImportMap.from_json(import_map).imports.values).uniq!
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
      # Tailwind comes from another host; the page pins it by its integrity hash.
      own_addresses = asset_addresses(spec.get("/login").body).select(&.starts_with?('/'))

      own_addresses.each do |address|
        response = spec.get(address)
        response.status_code.should eq(200), "#{address} answered #{response.status_code}"
        (response.body == File.read("public#{address}")).should be_true, "#{address} answered with other content"
      end
      own_addresses.map(&.sub(/login_controller-[0-9a-f]+/, "login_controller-HASH")).sort!.should eq([
        "/css/main.css",
        "/favicon.ico",
        "/favicon.png",
        "/javascript/login_controller-HASH.js",
        "/js/amber.js",
        "/vendor/stimulus-3.2.2.js",
        "/vendor/turbo-7.3.0.js",
      ])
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
