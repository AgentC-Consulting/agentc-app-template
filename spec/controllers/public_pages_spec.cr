require "./spec_helper"

class PublicPagesSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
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
      response.body.should contain("/vendor/stimulus-3.2.2.js")
      response.body.should contain(%(integrity="sha384-))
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
