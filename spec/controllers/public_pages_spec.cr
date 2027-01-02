require "digest/sha256"
require "./spec_helper"

class PublicPagesSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
end

# What each name in the import map must answer with. The vendor files have the same
# SHA-256 values in bin/setup and the Dockerfile.
private MODULE_SHA256 = {
  "@hotwired/stimulus" => "23deecdac6f36c08e8f39fbed6b27f60c850cacad3a34eb71194462b7b1647f3",
  "@hotwired/turbo"    => "22b55635ee2fa87f977c1deb6c1458603792eaf7d26a933be1e3172c2af7f78b",
  "login_controller"   => Digest::SHA256.hexdigest(File.read("src/javascript/login_controller.js")),
}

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

    it "serves every module the page's import map names" do
      spec.get("/login").body.should contain(AssetConfig.import_map_html)
      import_map = AssetConfig.front_loader.should_not(be_nil).get_import_map
      served_sha256 = import_map.imports.to_h do |entry|
        response = spec.get(entry.first_value.to_s)
        {entry.first_key, response.status_code == 200 ? Digest::SHA256.hexdigest(response.body) : "#{entry.first_value} answered #{response.status_code}"}
      end
      served_sha256.should eq(MODULE_SHA256)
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
