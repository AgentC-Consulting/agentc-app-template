require "./spec_helper"

class AuthenticationSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
end

describe Public::SessionController do
  spec = AuthenticationSpec.new

  describe "#create" do
    it "returns the JSON redirect used by the login controller" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      response = visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular", accept: "application/json")
      response.status_code.should eq(200)
      response.body.should eq(%({"redirect_url":"/dashboard"}))
      visitor.visit("/dashboard").status_code.should eq(200)
    end

    context "at the boundary" do
      it "accepts the six-character form boundary and redirects to the dashboard" do
        spec.create_regular_user("reader@example.com", "abcdef")
        visitor = SessionVisitor.new
        response = visitor.sign_in("email=reader%40example.com&password=abcdef")
        response.status_code.should eq(302)
        response.headers["Location"].should eq("/dashboard")
        visitor.visit("/dashboard").body.should contain("reader@example.com")
      end
    end

    context "just past the boundary" do
      it "rejects a correct but five-character password on the server" do
        spec.create_regular_user("short@example.com", "abcde")
        visitor = SessionVisitor.new
        response = visitor.sign_in("email=short%40example.com&password=abcde", accept: "application/json")
        response.status_code.should eq(200)
        response.body.should eq(%({"redirect_url":"/login"}))
        response.body.should_not contain("/dashboard")
        visitor.visit("/dashboard").headers["Location"].should eq("/login")
      end

      it "rejects a missing CSRF token with the CSRF refusal message and establishes no session" do
        spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.visit("/login")
        response = visitor.post("/login", HTTP::Headers{"Accept" => "application/json", "Host" => "localhost"}, "email=test%40example.com&password=agentc-placeholder:regular")
        response.status_code.should eq(403)
        response.body.should contain("CSRF check failed.")
        visitor.visit("/dashboard").headers["Location"].should eq("/login")

        plain_response = spec.post("/login", body: "email=test%40example.com&password=agentc-placeholder:regular")
        plain_response.status_code.should eq(403)
        plain_response.body.should contain("CSRF check failed.")
      end

      {
        "wrong password"   => "email=test%40example.com&password=abcdeg",
        "short password"   => "email=test%40example.com&password=abcde",
        "unknown email"    => "email=nobody%40example.com&password=abcdef",
        "missing email"    => "password=abcdef",
        "missing password" => "email=test%40example.com",
        "empty password"   => "email=test%40example.com&password=",
      }.each do |reason, body|
        it "refuses #{reason} and keeps the visitor signed out" do
          spec.create_regular_user("test@example.com", "abcdef")
          visitor = SessionVisitor.new
          response = visitor.sign_in(body)
          response.status_code.should eq(302)
          response.headers["Location"].should eq("/login")
          visitor.visit("/login").body.should contain("There was a problem with the email or password. Please try again.")
          visitor.visit("/dashboard").headers["Location"].should eq("/login")
        end
      end
    end
  end

  describe "User model authentication" do
    it "authenticates regular user with correct password" do
      user = spec.create_regular_user("test@example.com", "agentc-placeholder:regular")

      authenticated = Users::Regular.authenticate("test@example.com", "agentc-placeholder:regular")
      authenticated.should_not be_nil
      authenticated.try(&.id).should eq(user.id)
    end

    it "authenticates admin user with correct password" do
      admin = spec.create_admin_user("admin@example.com", "adminpass")

      authenticated = Users::Admin.authenticate("admin@example.com", "adminpass")
      authenticated.should_not be_nil
      authenticated.try(&.id).should eq(admin.id)
    end

    it "rejects authentication with wrong password" do
      spec.create_regular_user("test@example.com", "agentc-placeholder:regular")

      authenticated = Users::Regular.authenticate("test@example.com", "wrongpass")
      authenticated.should be_nil
    end

    it "rejects authentication with non-existent email" do
      authenticated = Users::Regular.authenticate("nobody@example.com", "password")
      authenticated.should be_nil
    end
  end

  describe "Password hashing" do
    it "stores hashed password, not plaintext" do
      user = spec.create_regular_user("test@example.com", "agentc-placeholder:regular")

      user.password_digest.should_not eq("agentc-placeholder:regular")
      user.password_digest.should_not be_empty
      user.password_digest.size.should be > 20 # Bcrypt hashes are long
    end

    it "can verify password after save" do
      user = spec.create_regular_user("test@example.com", "agentc-placeholder:regular")

      verified = user.authenticate("agentc-placeholder:regular")
      verified.should_not be_nil
    end
  end
end
