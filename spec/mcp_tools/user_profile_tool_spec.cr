require "../spec_helper"
require "../support/admin_example_tool"

describe McpTools::UserProfileTool do
  describe "#execute" do
    it "uses the account that signed in" do
      user = TestHelpers.create_regular_user("profile@example.com", TestHelpers::SIX_CHARACTERS)
      input = McpTools::ToolRequest.from_json(%({"action":"get"}))
      McpTools::UserProfileTool.new.execute(input, user).should contain(user.email)
    end

    context "at the boundary" do
      it "reports that editable fields are still a scaffold" do
        input = McpTools::ToolRequest.from_json(%({"action":"update"}))
        McpTools::UserProfileTool.new.execute(input, Users::Regular.new).should contain("Profile updates require editable profile fields")
      end
    end

    context "just past the boundary" do
      it "enforces the declared permission even on a direct call" do
        input = McpTools::ToolRequest.from_json(%({"action":"get"}))
        result = AdminExampleTool.new.execute(input, Users::Regular.new)
        result.should eq(%({"error":"You don't have permission to execute this tool","success":false}))
      end

      it "refuses unknown and missing actions" do
        [%({"action":"gets"}), "{}"].each do |body|
          input = McpTools::ToolRequest.from_json(body)
          result = McpTools::UserProfileTool.new.execute(input, Users::Regular.new)
          result.should_not contain("profile")
          result.should contain("Expected action get")
        end
      end
    end
  end
end
