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
