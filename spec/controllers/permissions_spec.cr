require "./spec_helper"
require "../mcp_tools/registry_spec"

class PermissionsSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
end

describe "Permission-Based Access Control" do
  spec = PermissionsSpec.new

  describe "MCP Tools access control" do
    it "hides and refuses admin tools for a regular user" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      tools = visitor.visit("/mcp/tools", "application/json")
      tools.status_code.should eq(200)
      tools.body.should contain("user_profile")
      tools.body.should_not contain("admin_example")
      visitor.execute("admin_example").status_code.should eq(403)
      visitor.execute("user_profile").body.should contain("test@example.com")
    end

    it "serves the signed-in history and configuration placeholders" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      visitor.visit("/mcp/tools/history", "application/json").body.should contain(%("executions":[]))
      visitor.visit("/mcp/tools/configurations", "application/json").body.should contain(%("configurations":{}))
      visitor.execute("missing").status_code.should eq(403)
      response = visitor.execute("user_profile", %({"action":1}))
      response.status_code.should eq(422)
      response.body.should contain("Invalid tool request")
    end

    it "allows admin tools and keeps equal numeric ids in separate user tables distinct" do
      regular = spec.create_regular_user
      admin = spec.create_admin_user
      admin.id.should eq(regular.id)
      visitor = SessionVisitor.new
      visitor.sign_in("email=admin%40example.com&password=agentc-placeholder:admin")
      visitor.visit("/mcp/tools", "application/json").body.should contain("admin_example")
      visitor.execute("admin_example").status_code.should eq(200)
      profile = visitor.execute("user_profile")
      profile.body.should contain("admin@example.com")
      profile.body.should_not contain("test@example.com")
    end
  end

  describe "User type identification" do
    it "correctly identifies Users::Regular" do
      user = spec.create_regular_user

      user.should be_a(Users::Regular)
      user.should_not be_a(Users::Admin)
    end

    it "correctly identifies Users::Admin" do
      admin = spec.create_admin_user

      admin.should be_a(Users::Admin)
      admin.should_not be_a(Users::Regular)
    end

    it "uses union type for current_user" do
      # CurrentUser type alias should allow both Regular and Admin
      user : CurrentUser = spec.create_regular_user
      admin : CurrentUser = spec.create_admin_user

      user.should be_a(Users::Regular)
      admin.should be_a(Users::Admin)
    end
  end

  describe "Admin-specific features" do
    it "generates API credentials for new admins" do
      admin = spec.create_admin_user

      admin.api_key.should_not be_nil
      admin.api_secret.should_not be_nil
      admin.api_key.to_s.size.should be > 20
      admin.api_secret.to_s.size.should be > 20
    end

    it "does not generate API credentials for regular users" do
      user = spec.create_regular_user

      # Regular users don't have api_key/api_secret columns
      user.responds_to?(:api_key).should be_false
    end

    it "allows API key authentication for admins" do
      admin = spec.create_admin_user
      api_key = admin.api_key || fail "Expected generated value"
      api_secret = admin.api_secret || fail "Expected generated value"

      authenticated = Users::Admin.authenticate_by_api_key(api_key, api_secret)
      authenticated.should_not be_nil
      authenticated.try(&.id).should eq(admin.id)
    end

    it "rejects API authentication with wrong secret" do
      admin = spec.create_admin_user
      api_key = admin.api_key || fail "Expected generated value"

      authenticated = Users::Admin.authenticate_by_api_key(api_key, "wrong_secret")
      authenticated.should be_nil
    end
  end
end
