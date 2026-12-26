require "./spec_helper"

class PermissionsSpec
  include RequestHelper
  include TestHelpers

  def handler
    Amber::Server.instance.handler
  end
end

describe Authenticated::McpToolsController do
  spec = PermissionsSpec.new

  describe "#list" do
    it "returns the catalog visible to a signed-in regular user" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      tools = visitor.visit("/mcp/tools", "application/json")
      tools.status_code.should eq(200)
      tools.body.should contain("user_profile")
      tools.body.should_not contain("admin_example")
    end

    context "at the boundary" do
      it "includes admin tools in the catalog for an admin user" do
        spec.create_admin_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=admin%40example.com&password=agentc-placeholder:admin")
        tools = visitor.visit("/mcp/tools", "application/json")
        tools.status_code.should eq(200)
        tools.body.should contain("user_profile")
        tools.body.should contain("admin_example")
      end
    end

    context "just past the boundary" do
      it "refuses an anonymous catalog request with a sign-in redirect" do
        response = SessionVisitor.new.visit("/mcp/tools", "application/json")
        response.status_code.should eq(302)
        response.headers["Location"].should eq("/login")
        response.body.should_not contain("user_profile")
      end
    end
  end

  describe "#execute" do
    it "runs permitted tools and isolates equal numeric ids across user tables" do
      regular = spec.create_regular_user
      admin = spec.create_admin_user
      admin.id.should eq(regular.id)

      regular_visitor = SessionVisitor.new
      regular_visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      regular_profile = regular_visitor.execute("user_profile")
      regular_profile.status_code.should eq(200)
      regular_profile.body.should contain("test@example.com")
      regular_profile.body.should_not contain("admin@example.com")

      admin_visitor = SessionVisitor.new
      admin_visitor.sign_in("email=admin%40example.com&password=agentc-placeholder:admin")
      admin_visitor.execute("admin_example").status_code.should eq(200)
      admin_profile = admin_visitor.execute("user_profile")
      admin_profile.status_code.should eq(200)
      admin_profile.body.should contain("admin@example.com")
      admin_profile.body.should_not contain("test@example.com")
    end

    context "at the boundary" do
      it "allows an admin to execute an admin-restricted tool" do
        spec.create_admin_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=admin%40example.com&password=agentc-placeholder:admin")
        response = visitor.execute("admin_example", %({"action":"get"}))
        response.status_code.should eq(200)
        response.body.should contain("admin@example.com")
      end
    end

    context "just past the boundary" do
      it "refuses admin and unknown tools for a regular user with the permission error payload" do
        spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")

        {"admin_example", "missing"}.each do |tool_name|
          response = visitor.execute(tool_name)
          response.status_code.should eq(403)
          response.body.should contain("You don't have permission to execute this tool")
          response.body.should contain(%("success":false))
          response.body.should_not contain(%("success":true))
        end
      end

      it "refuses empty and malformed application/json bodies with 400 and reason" do
        spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")

        empty_response = visitor.execute("user_profile", "")
        empty_response.status_code.should eq(400)
        empty_response.body.should contain("The JSON request body is empty.")
        empty_response.body.should_not contain(%("success":true))

        ["{", "{]"].each do |malformed|
          response = visitor.execute("user_profile", malformed)
          response.status_code.should eq(400)
          response.body.should contain("Invalid JSON request document.")
          response.body.should_not contain(%("success":true))
        end
      end

      it "refuses empty, malformed, and wrong-typed payloads reaching ToolRequest.from_json with 422 and reason" do
        spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")

        [
          {"{\"action\":1}", "application/json"},
          {"[]", "application/json"},
          {"", "text/plain"},
          {"{", "text/plain"},
        ].each do |body, content_type|
          response = visitor.execute("user_profile", body, content_type: content_type)
          response.status_code.should eq(422)
          response.body.should contain("Invalid tool request")
          response.body.should contain(%("success":false))
          response.body.should_not contain(%("success":true))
        end
      end
    end
  end

  describe "#history" do
    it "serves the signed-in history placeholder" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      response = visitor.visit("/mcp/tools/history", "application/json")
      response.status_code.should eq(200)
      response.body.should contain(%("executions":[]))
    end

    context "at the boundary" do
      it "includes the signed-in user id in the history payload" do
        user = spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
        response = visitor.visit("/mcp/tools/history", "application/json")
        response.status_code.should eq(200)
        response.body.should contain(%("user_id":#{user.id}))
      end
    end

    context "just past the boundary" do
      it "refuses anonymous access to history with a sign-in redirect" do
        response = SessionVisitor.new.visit("/mcp/tools/history", "application/json")
        response.status_code.should eq(302)
        response.headers["Location"].should eq("/login")
        response.body.should_not contain("executions")
      end
    end
  end

  describe "#configurations" do
    it "serves the signed-in configuration placeholder" do
      spec.create_regular_user
      visitor = SessionVisitor.new
      visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
      response = visitor.visit("/mcp/tools/configurations", "application/json")
      response.status_code.should eq(200)
      response.body.should contain(%("configurations":{}))
    end

    context "at the boundary" do
      it "includes the signed-in user id in the configurations payload" do
        user = spec.create_regular_user
        visitor = SessionVisitor.new
        visitor.sign_in("email=test%40example.com&password=agentc-placeholder:regular")
        response = visitor.visit("/mcp/tools/configurations", "application/json")
        response.status_code.should eq(200)
        response.body.should contain(%("user_id":#{user.id}))
      end
    end

    context "just past the boundary" do
      it "refuses anonymous access to configurations with a sign-in redirect" do
        response = SessionVisitor.new.visit("/mcp/tools/configurations", "application/json")
        response.status_code.should eq(302)
        response.headers["Location"].should eq("/login")
        response.body.should_not contain("configurations")
      end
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
