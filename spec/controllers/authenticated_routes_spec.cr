require "./spec_helper"

class AuthenticatedRoutesSpec
  include TestHelpers
end

describe "#call" do
  fixtures = AuthenticatedRoutesSpec.new

  it "allows a visitor to open the sign-in page" do
    SessionVisitor.new.visit("/login").status_code.should eq(200)
  end

  context "just past the boundary without a session" do
    ["/dashboard", "/settings", "/profile", "/mcp/tools"].each do |path|
      it "redirects an anonymous visit to #{path} and explains why" do
        visitor = SessionVisitor.new
        response = visitor.visit(path)
        response.status_code.should eq(302)
        response.body.should_not contain("Account type")
        response.headers["Location"].should eq("/login")
        visitor.visit("/login").body.should contain("Please Sign In")
      end
    end
  end

  context "at the boundary with a valid session" do
    {"user@example.com" => "Regular", "admin@example.com" => "Admin"}.each do |email, role|
      it "shows only the signed-in #{role} user, then clears the session on logout" do
        fixtures.create_regular_user("user@example.com", "agentc-placeholder:regular")
        fixtures.create_admin_user("admin@example.com", "agentc-placeholder:regular")
        visitor = SessionVisitor.new
        visitor.visit("/dashboard").headers["Location"].should eq("/login")
        sign_in = visitor.sign_in("email=#{URI.encode_www_form(email)}&password=agentc-placeholder:regular")
        sign_in.status_code.should eq(302)
        sign_in.headers["Location"].should eq("/dashboard")
        dashboard = visitor.visit("/dashboard")
        dashboard.status_code.should eq(200)
        dashboard.body.should contain(email)
        ["/settings", "/profile"].each do |path|
          profile = visitor.visit("#{path}?user_id=2")
          profile.status_code.should eq(200)
          profile.body.should contain(email)
          profile.body.should contain(role)
          profile.body.should_not contain(email == "user@example.com" ? "admin@example.com" : "user@example.com")
        end
        logout = visitor.visit("/logout")
        logout.status_code.should eq(302)
        logout.headers["Location"].should eq("/")
        visitor.visit("/dashboard").headers["Location"].should eq("/login")
      end
    end
  end
end

describe Authenticated::DashboardController do
  fixtures = AuthenticatedRoutesSpec.new

  describe "#profile" do
    it "renders the signed-in user's account type and email" do
      fixtures.create_regular_user("user@example.com", "agentc-placeholder:regular")
      visitor = SessionVisitor.new
      visitor.sign_in("email=user%40example.com&password=agentc-placeholder:regular")
      response = visitor.visit("/profile")
      response.status_code.should eq(200)
      response.body.should contain("Account type: Regular")
      response.body.should contain("user@example.com")
    end

    context "at the boundary" do
      it "renders Admin account type for an admin session and ignores query user_id" do
        fixtures.create_regular_user("user@example.com", "agentc-placeholder:regular")
        fixtures.create_admin_user("admin@example.com", "agentc-placeholder:admin")
        visitor = SessionVisitor.new
        visitor.sign_in("email=admin%40example.com&password=agentc-placeholder:admin")
        response = visitor.visit("/profile?user_id=1")
        response.status_code.should eq(200)
        response.body.should contain("Account type: Admin")
        response.body.should contain("admin@example.com")
        response.body.should_not contain("user@example.com")
      end
    end

    context "just past the boundary" do
      it "refuses an unauthenticated profile request with a redirect to /login" do
        visitor = SessionVisitor.new
        response = visitor.visit("/profile")
        response.status_code.should eq(302)
        response.headers["Location"].should eq("/login")
        response.body.should_not contain("Account type")
      end
    end
  end
end

private class CurrentUserProbeController < Authenticated::BaseAuthenticatedController
  def probe : CurrentUser
    current_user
  end
end

describe Authenticated::BaseAuthenticatedController do
  describe "#current_user" do
    it "returns the authenticated user attached to the request context" do
      user = TestHelpers.create_regular_user("probe@example.com", TestHelpers::SIX_CHARACTERS)
      io = IO::Memory.new
      context = HTTP::Server::Context.new(HTTP::Request.new("GET", "/profile"), HTTP::Server::Response.new(io))
      context.current_user = user
      CurrentUserProbeController.new(context).probe.should eq(user)
    end

    context "at the boundary" do
      it "returns an admin user when present on the request context" do
        admin = TestHelpers.create_admin_user("probe-admin@example.com", TestHelpers::SIX_CHARACTERS)
        io = IO::Memory.new
        context = HTTP::Server::Context.new(HTTP::Request.new("GET", "/profile"), HTTP::Server::Response.new(io))
        context.current_user = admin
        CurrentUserProbeController.new(context).probe.should eq(admin)
      end
    end

    context "just past the boundary" do
      it "raises Forbidden when no user is attached to the request context" do
        io = IO::Memory.new
        context = HTTP::Server::Context.new(HTTP::Request.new("GET", "/profile"), HTTP::Server::Response.new(io))
        expect_raises(Amber::Exceptions::Forbidden, "Please Sign In") do
          CurrentUserProbeController.new(context).probe
        end
      end
    end
  end
end
